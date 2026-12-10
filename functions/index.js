/**
 * Cloud Functions – chia tiền khi Tasker hoàn thành công việc.
 *  - Tasker nhận: giá * (1 - phí nền tảng - hoa hồng Agent)
 *  - Agent nhận : giá * hoa hồng Agent
 * Tỉ lệ cấu hình tại settings/commission { platformRate, agentRate }.
 */
const { onDocumentUpdated, onDocumentWritten } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

initializeApp();
const db = getFirestore();

exports.onJobCompleted = onDocumentUpdated(
  { document: 'jobs/{jobId}', region: 'asia-southeast1' },
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    if (!after || before.status === 'completed' || after.status !== 'completed') return;
    if (!after.taskerId || !after.agentId) return;

    const jobRef = event.data.after.ref;

    await db.runTransaction(async (tx) => {
      const fresh = await tx.get(jobRef);
      if (fresh.get('payoutDone')) return; // chống chạy trùng

      const settingsSnap = await tx.get(db.doc('settings/commission'));
      const s = settingsSnap.data() || {};
      const platformRate = typeof s.platformRate === 'number' ? s.platformRate : 0.2;
      const agentRate = typeof s.agentRate === 'number' ? s.agentRate : 0.1;

      const price = Number(after.price) || 0;
      const agentAmount = Math.round(price * agentRate);
      const taskerAmount = Math.max(0, Math.round(price * (1 - platformRate - agentRate)));
      const now = FieldValue.serverTimestamp();
      const serviceNote = `Việc ${event.params.jobId.substring(0, 6).toUpperCase()}`;

      tx.set(db.collection('transactions').doc(), {
        userId: after.taskerId,
        type: 'job_income',
        amount: taskerAmount,
        jobId: event.params.jobId,
        note: serviceNote,
        createdAt: now,
      });
      tx.set(db.collection('transactions').doc(), {
        userId: after.agentId,
        type: 'agent_commission',
        amount: agentAmount,
        jobId: event.params.jobId,
        note: `${serviceNote} · Tasker ${after.taskerName || ''}`,
        createdAt: now,
      });
      tx.update(db.doc(`users/${after.taskerId}`), {
        balance: FieldValue.increment(taskerAmount),
        completedJobs: FieldValue.increment(1),
      });
      tx.update(db.doc(`users/${after.agentId}`), {
        balance: FieldValue.increment(agentAmount),
      });
      tx.update(jobRef, {
        payoutDone: true,
        taskerAmount,
        agentAmount,
        platformAmount: price - taskerAmount - agentAmount,
      });
    });
  }
);

/* ------------------------------------------------------------------
 * Bảng việc công khai (publicJobs) – hiển thị ở màn hình đăng nhập.
 * Chỉ chứa thông tin không nhạy cảm: dịch vụ, khu vực, giờ, thù lao.
 * KHÔNG chứa tên / SĐT / địa chỉ chi tiết của khách.
 * ------------------------------------------------------------------ */
const AREA_RE = /^(quận|quan|huyện|huyen|q\.?\s*\d|thị xã|thi xa|tp\.?\s*thủ đức|thành phố thủ đức)/i;

/** Lấy khu vực (quận/huyện) từ địa chỉ, bỏ phần số nhà / tên đường. */
function areaOf(address) {
  const parts = String(address || '')
    .split(',')
    .map((p) => p.trim())
    .filter(Boolean);
  if (parts.length < 2) return '';
  const rest = parts.slice(1);
  return rest.find((p) => AREA_RE.test(p)) || rest[rest.length - 1];
}

function publicView(job) {
  return {
    service: job.service || 'cleaning',
    area: areaOf(job.address),
    scheduledAt: job.scheduledAt,
    durationHours: Number(job.durationHours) || 2,
    price: Number(job.price) || 0,
    createdAt: job.createdAt || FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

function isPublishable(job) {
  return (
    job &&
    job.status === 'open' &&
    job.scheduledAt &&
    job.scheduledAt.toMillis() > Date.now() - 60 * 60 * 1000
  );
}

exports.syncPublicJob = onDocumentWritten(
  { document: 'jobs/{jobId}', region: 'asia-southeast1' },
  async (event) => {
    const after = event.data.after.exists ? event.data.after.data() : null;
    const ref = db.doc(`publicJobs/${event.params.jobId}`);
    if (isPublishable(after)) {
      await ref.set(publicView(after));
    } else {
      await ref.delete();
    }
  }
);

/** Định kỳ: đồng bộ lại toàn bộ (backfill lần đầu) và dọn việc đã quá giờ. */
exports.refreshPublicJobs = onSchedule(
  { schedule: 'every 30 minutes', region: 'asia-southeast1', timeZone: 'Asia/Ho_Chi_Minh' },
  async () => {
    const since = new Date(Date.now() - 60 * 60 * 1000);
    const [open, mirrored] = await Promise.all([
      db.collection('jobs').where('status', '==', 'open').where('scheduledAt', '>=', since).get(),
      db.collection('publicJobs').select().get(),
    ]);
    const keep = new Set(open.docs.map((d) => d.id));
    const writer = db.bulkWriter();
    open.docs.forEach((d) => writer.set(db.doc(`publicJobs/${d.id}`), publicView(d.data())));
    mirrored.docs.forEach((d) => {
      if (!keep.has(d.id)) writer.delete(d.ref);
    });
    await writer.close();
  }
);
