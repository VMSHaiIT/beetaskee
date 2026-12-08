/**
 * Cloud Functions – chia tiền khi Tasker hoàn thành công việc.
 *  - Tasker nhận: giá * (1 - phí nền tảng - hoa hồng Agent)
 *  - Agent nhận : giá * hoa hồng Agent
 * Tỉ lệ cấu hình tại settings/commission { platformRate, agentRate }.
 */
const { onDocumentUpdated } = require('firebase-functions/v2/firestore');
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
