import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/repository.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Kết quả trả về màn đăng nhập khi người xem muốn nhận việc.
enum UrgentJobsAction { login, register }

enum TimeWindow { all, next2h, today, tomorrow, week }

String timeWindowLabel(TimeWindow w) => switch (w) {
      TimeWindow.all => 'Mọi thời gian',
      TimeWindow.next2h => '2 giờ tới',
      TimeWindow.today => 'Hôm nay',
      TimeWindow.tomorrow => 'Ngày mai',
      TimeWindow.week => '7 ngày tới',
    };

enum JobSort { urgent, priceHigh, pricePerHour, newest }

String jobSortLabel(JobSort s) => switch (s) {
      JobSort.urgent => 'Gấp nhất',
      JobSort.priceHigh => 'Thù lao cao nhất',
      JobSort.pricePerHour => 'Thù lao / giờ cao nhất',
      JobSort.newest => 'Mới đăng',
    };

Color urgencyColor(Urgency u) => switch (u) {
      Urgency.now => AppColors.red,
      Urgency.urgent => AppColors.primary,
      Urgency.today => AppColors.blue,
      Urgency.upcoming => AppColors.grey,
    };

/// Bộ lọc việc làm (bất biến để dễ so sánh / đặt lại).
class JobFilter {
  final String query;
  final TimeWindow window;
  final Set<Urgency> urgencies;
  final Set<String> services;
  final Set<String> areas;
  final num minPrice;
  final double? maxDuration;
  final JobSort sort;

  const JobFilter({
    this.query = '',
    this.window = TimeWindow.all,
    this.urgencies = const {},
    this.services = const {},
    this.areas = const {},
    this.minPrice = 0,
    this.maxDuration,
    this.sort = JobSort.urgent,
  });

  JobFilter copyWith({
    String? query,
    TimeWindow? window,
    Set<Urgency>? urgencies,
    Set<String>? services,
    Set<String>? areas,
    num? minPrice,
    double? Function()? maxDuration,
    JobSort? sort,
  }) =>
      JobFilter(
        query: query ?? this.query,
        window: window ?? this.window,
        urgencies: urgencies ?? this.urgencies,
        services: services ?? this.services,
        areas: areas ?? this.areas,
        minPrice: minPrice ?? this.minPrice,
        maxDuration: maxDuration != null ? maxDuration() : this.maxDuration,
        sort: sort ?? this.sort,
      );

  /// Số nhóm lọc nâng cao đang bật (không tính ô tìm kiếm và sắp xếp).
  int get activeCount =>
      (window != TimeWindow.all ? 1 : 0) +
      (urgencies.isNotEmpty ? 1 : 0) +
      (services.isNotEmpty ? 1 : 0) +
      (areas.isNotEmpty ? 1 : 0) +
      (minPrice > 0 ? 1 : 0) +
      (maxDuration != null ? 1 : 0);

  bool _inWindow(DateTime t, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (window) {
      TimeWindow.all => true,
      TimeWindow.next2h => t.isBefore(now.add(const Duration(hours: 2))),
      TimeWindow.today => t.isBefore(today.add(const Duration(days: 1))),
      TimeWindow.tomorrow => !t.isBefore(today.add(const Duration(days: 1))) &&
          t.isBefore(today.add(const Duration(days: 2))),
      TimeWindow.week => t.isBefore(today.add(const Duration(days: 8))),
    };
  }

  List<PublicJob> apply(List<PublicJob> jobs, DateTime now) {
    final q = query.trim().toLowerCase();
    final out = jobs.where((j) {
      if (j.scheduledAt.isBefore(now.subtract(const Duration(minutes: 30)))) return false;
      if (!_inWindow(j.scheduledAt, now)) return false;
      if (urgencies.isNotEmpty && !urgencies.contains(urgencyOf(j.scheduledAt, now))) {
        return false;
      }
      if (services.isNotEmpty && !services.contains(j.service)) return false;
      if (areas.isNotEmpty && !areas.contains(j.area)) return false;
      if (j.price < minPrice) return false;
      if (maxDuration != null && j.durationHours > maxDuration!) return false;
      if (q.isNotEmpty &&
          !serviceName(j.service).toLowerCase().contains(q) &&
          !j.area.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    double perHour(PublicJob j) => j.price / (j.durationHours <= 0 ? 1 : j.durationHours);
    out.sort(switch (sort) {
      JobSort.urgent => (a, b) => a.scheduledAt.compareTo(b.scheduledAt),
      JobSort.priceHigh => (a, b) => b.price.compareTo(a.price),
      JobSort.pricePerHour => (a, b) => perHour(b).compareTo(perHour(a)),
      JobSort.newest => (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    });
    return out;
  }
}

class UrgentJobsScreen extends StatefulWidget {
  const UrgentJobsScreen({super.key});
  @override
  State<UrgentJobsScreen> createState() => _UrgentJobsScreenState();
}

class _UrgentJobsScreenState extends State<UrgentJobsScreen> {
  late final Stream<List<PublicJob>> _stream;
  final _search = TextEditingController();
  JobFilter _filter = const JobFilter();
  DateTime _now = DateTime.now();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _stream = context.read<Repository>().watchPublicJobs();
    // Cập nhật đếm ngược mỗi 30 giây.
    _ticker = Timer.periodic(
        const Duration(seconds: 30), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _set(JobFilter f) => setState(() => _filter = f);

  void _reset() {
    _search.clear();
    _set(JobFilter(sort: _filter.sort));
  }

  Future<void> _openFilters(List<PublicJob> all) async {
    final result = await showModalBottomSheet<JobFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _FilterSheet(initial: _filter, jobs: all, now: _now),
    );
    if (result != null) _set(result);
  }

  Future<void> _openSort() async {
    final result = await showModalBottomSheet<JobSort>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Sắp xếp theo',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          ),
          for (final s in JobSort.values)
            ListTile(
              title: Text(jobSortLabel(s)),
              trailing: s == _filter.sort
                  ? const Icon(Icons.check_circle, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (result != null) _set(_filter.copyWith(sort: result));
  }

  void _openJob(PublicJob job) async {
    final action = await showModalBottomSheet<UrgentJobsAction>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _JobPreviewSheet(job: job, now: _now),
    );
    if (action != null && mounted) Navigator.pop(context, action);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Việc đang cần gấp')),
        body: StreamBuilder<List<PublicJob>>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return const EmptyView(
                  icon: Icons.cloud_off_outlined,
                  text: 'Không tải được danh sách việc.\nVui lòng thử lại sau.');
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!
                .where((j) => j.scheduledAt
                    .isAfter(_now.subtract(const Duration(minutes: 30))))
                .toList();
            final jobs = _filter.apply(all, _now);
            return Column(children: [
              _Header(
                all: all,
                now: _now,
                filter: _filter,
                search: _search,
                onChanged: _set,
                onOpenFilters: () => _openFilters(all),
                onOpenSort: _openSort,
              ),
              Expanded(
                child: jobs.isEmpty
                    ? _EmptyResult(
                        hasFilter: _filter.activeCount > 0 || _filter.query.isNotEmpty,
                        onReset: _reset)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: jobs.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => i == 0
                            ? Text('${jobs.length} việc phù hợp',
                                style: const TextStyle(
                                    color: AppColors.grey, fontWeight: FontWeight.w600))
                            : _UrgentJobCard(
                                job: jobs[i - 1],
                                now: _now,
                                onTap: () => _openJob(jobs[i - 1])),
                      ),
              ),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------------------
// Header: tìm kiếm, thống kê mức độ gấp, chip lọc nhanh
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  final List<PublicJob> all;
  final DateTime now;
  final JobFilter filter;
  final TextEditingController search;
  final ValueChanged<JobFilter> onChanged;
  final VoidCallback onOpenFilters;
  final VoidCallback onOpenSort;

  const _Header({
    required this.all,
    required this.now,
    required this.filter,
    required this.search,
    required this.onChanged,
    required this.onOpenFilters,
    required this.onOpenSort,
  });

  @override
  Widget build(BuildContext context) {
    final counts = {for (final u in Urgency.values) u: 0};
    for (final j in all) {
      counts[urgencyOf(j.scheduledAt, now)] = counts[urgencyOf(j.scheduledAt, now)]! + 1;
    }

    void toggleUrgency(Urgency u) {
      final next = {...filter.urgencies};
      next.contains(u) ? next.remove(u) : next.add(u);
      onChanged(filter.copyWith(urgencies: next));
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: search,
              onChanged: (v) => onChanged(filter.copyWith(query: v)),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Tìm dịch vụ, quận/huyện…',
                prefixIcon: const Icon(Icons.search),
                fillColor: AppColors.bg,
                suffixIcon: filter.query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          search.clear();
                          onChanged(filter.copyWith(query: ''));
                        }),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _SquareButton(
            icon: Icons.tune,
            badge: filter.activeCount,
            tooltip: 'Bộ lọc',
            onTap: onOpenFilters,
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final u in [Urgency.now, Urgency.urgent, Urgency.today]) ...[
            Expanded(
              child: _StatTile(
                label: urgencyLabel(u),
                count: counts[u]!,
                color: urgencyColor(u),
                selected: filter.urgencies.contains(u),
                onTap: () => toggleUrgency(u),
              ),
            ),
            if (u != Urgency.today) const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _PillButton(
              icon: Icons.swap_vert,
              label: jobSortLabel(filter.sort),
              selected: false,
              onTap: onOpenSort,
            ),
            const SizedBox(width: 8),
            Container(width: 1, height: 22, color: const Color(0xFFE0E0E0)),
            const SizedBox(width: 8),
            for (final w in TimeWindow.values) ...[
              _PillButton(
                label: timeWindowLabel(w),
                selected: filter.window == w,
                onTap: () => onChanged(filter.copyWith(window: w)),
              ),
              const SizedBox(width: 8),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _StatTile(
      {required this.label,
      required this.count,
      required this.color,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? color.withValues(alpha: 0.12) : AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? color : Colors.transparent, width: 1.4),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.grey)),
                ),
              ]),
              const SizedBox(height: 4),
              Text('$count',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: count == 0 ? AppColors.grey : Colors.black87)),
            ]),
          ),
        ),
      );
}

class _PillButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _PillButton(
      {this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AppColors.primary : Colors.white,
        shape: StadiumBorder(
            side: BorderSide(
                color: selected ? AppColors.primary : const Color(0xFFE0E0E0))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: selected ? Colors.white : Colors.black87),
                const SizedBox(width: 6),
              ],
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : Colors.black87)),
            ]),
          ),
        ),
      );
}

class _SquareButton extends StatelessWidget {
  final IconData icon;
  final int badge;
  final String tooltip;
  final VoidCallback onTap;
  const _SquareButton(
      {required this.icon, required this.badge, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: badge > 0 ? AppColors.primary : AppColors.bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                Icon(icon, color: badge > 0 ? Colors.white : Colors.black87),
                if (badge > 0)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: Text('$badge',
                          style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Thẻ việc
// ---------------------------------------------------------------------------

String countdown(DateTime t, DateTime now) {
  final d = t.difference(now);
  if (d.isNegative) return 'Đã đến giờ';
  if (d.inMinutes < 60) return 'Còn ${d.inMinutes} phút';
  if (d.inHours < 24) {
    final m = d.inMinutes % 60;
    return 'Còn ${d.inHours} giờ${m > 0 ? ' $m phút' : ''}';
  }
  return 'Còn ${d.inDays} ngày';
}

String hours(double h) => '${h.toStringAsFixed(h % 1 == 0 ? 0 : 1)} giờ';

String friendlyTime(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final hm = DateFormat('HH:mm').format(t);
  final diff = day.difference(today).inDays;
  if (diff == 0) return '$hm · Hôm nay';
  if (diff == 1) return '$hm · Ngày mai';
  return '$hm · ${DateFormat('EEE dd/MM', 'vi_VN').format(t)}';
}

class _UrgentJobCard extends StatelessWidget {
  final PublicJob job;
  final DateTime now;
  final VoidCallback onTap;
  const _UrgentJobCard({required this.job, required this.now, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final u = urgencyOf(job.scheduledAt, now);
    final color = urgencyColor(u);
    final perHour = job.price / (job.durationHours <= 0 ? 1 : job.durationHours);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    StatusChip(urgencyLabel(u), color),
                    const SizedBox(width: 8),
                    Icon(Icons.timer_outlined, size: 14, color: color),
                    const SizedBox(width: 3),
                    Text(countdown(job.scheduledAt, now),
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600, color: color)),
                    const Spacer(),
                    Text(money(job.price),
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 16)),
                  ]),
                  const SizedBox(height: 10),
                  Text(serviceName(job.service),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 14, runSpacing: 6, children: [
                    _Meta(Icons.access_time, friendlyTime(job.scheduledAt, now)),
                    _Meta(Icons.hourglass_bottom, hours(job.durationHours)),
                    _Meta(Icons.location_on_outlined,
                        job.area.isEmpty ? 'Chưa rõ khu vực' : job.area),
                    _Meta(Icons.payments_outlined, '${money(perHour)}/giờ'),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: AppColors.grey),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 13, color: Colors.black87)),
      ]);
}

class _EmptyResult extends StatelessWidget {
  final bool hasFilter;
  final VoidCallback onReset;
  const _EmptyResult({required this.hasFilter, required this.onReset});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          EmptyView(
            icon: hasFilter ? Icons.filter_alt_off_outlined : Icons.task_alt,
            text: hasFilter
                ? 'Không có việc nào khớp bộ lọc'
                : 'Hiện chưa có việc nào đang cần người.\nHãy quay lại sau nhé!',
          ),
          if (hasFilter)
            TextButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.refresh),
                label: const Text('Xóa bộ lọc')),
        ],
      );
}

// ---------------------------------------------------------------------------
// Bảng lọc nâng cao
// ---------------------------------------------------------------------------

class _FilterSheet extends StatefulWidget {
  final JobFilter initial;
  final List<PublicJob> jobs;
  final DateTime now;
  const _FilterSheet({required this.initial, required this.jobs, required this.now});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late JobFilter _f = widget.initial;

  static const _pricePresets = <num>[0, 200000, 300000, 500000];
  static const _durationPresets = <double?>[null, 2, 3, 4];

  Set<T> _toggle<T>(Set<T> s, T v) {
    final n = {...s};
    n.contains(v) ? n.remove(v) : n.add(v);
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final areas = widget.jobs.map((j) => j.area).where((a) => a.isNotEmpty).toSet().toList()
      ..sort();
    final serviceCounts = <String, int>{};
    for (final j in widget.jobs) {
      serviceCounts[j.service] = (serviceCounts[j.service] ?? 0) + 1;
    }
    final resultCount = _f.apply(widget.jobs, widget.now).length;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scroll) => SafeArea(
        child: Column(children: [
          const SizedBox(height: 10),
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: const Color(0xFFDDDDDD), borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: Row(children: [
              const Text('Bộ lọc',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () => setState(
                    () => _f = JobFilter(query: _f.query, sort: _f.sort)),
                child: const Text('Đặt lại'),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(controller: scroll, padding: const EdgeInsets.all(20), children: [
              const _SectionTitle('Thời gian'),
              _chips([
                for (final w in TimeWindow.values)
                  _choice(timeWindowLabel(w), _f.window == w,
                      () => setState(() => _f = _f.copyWith(window: w))),
              ]),
              const _SectionTitle('Mức độ gấp'),
              _chips([
                for (final u in Urgency.values)
                  _choice(urgencyLabel(u), _f.urgencies.contains(u),
                      () => setState(
                          () => _f = _f.copyWith(urgencies: _toggle(_f.urgencies, u))),
                      dot: urgencyColor(u)),
              ]),
              const _SectionTitle('Dịch vụ'),
              _chips([
                for (final e in kServices.entries)
                  _choice(
                      '${e.value}${serviceCounts[e.key] != null ? ' (${serviceCounts[e.key]})' : ''}',
                      _f.services.contains(e.key),
                      () => setState(
                          () => _f = _f.copyWith(services: _toggle(_f.services, e.key)))),
              ]),
              if (areas.isNotEmpty) ...[
                const _SectionTitle('Khu vực'),
                _chips([
                  for (final a in areas)
                    _choice(a, _f.areas.contains(a),
                        () => setState(() => _f = _f.copyWith(areas: _toggle(_f.areas, a)))),
                ]),
              ],
              const _SectionTitle('Thù lao tối thiểu'),
              _chips([
                for (final p in _pricePresets)
                  _choice(p == 0 ? 'Bất kỳ' : 'Từ ${money(p)}', _f.minPrice == p,
                      () => setState(() => _f = _f.copyWith(minPrice: p))),
              ]),
              const _SectionTitle('Thời lượng tối đa'),
              _chips([
                for (final d in _durationPresets)
                  _choice(d == null ? 'Bất kỳ' : 'Tối đa ${hours(d)}', _f.maxDuration == d,
                      () => setState(() => _f = _f.copyWith(maxDuration: () => d))),
              ]),
            ]),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context, _f),
              child: Text('Xem $resultCount việc'),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _chips(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Wrap(spacing: 8, runSpacing: 8, children: children),
      );

  Widget _choice(String label, bool selected, VoidCallback onTap, {Color? dot}) => FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: dot == null,
        avatar: dot == null
            ? null
            : Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        selectedColor: AppColors.primary.withValues(alpha: 0.14),
        checkmarkColor: AppColors.primary,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
            color: selected ? AppColors.primaryDark : Colors.black87,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
        side: BorderSide(color: selected ? AppColors.primary : const Color(0xFFE0E0E0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}

// ---------------------------------------------------------------------------
// Xem nhanh 1 việc → mời đăng nhập / đăng ký để nhận
// ---------------------------------------------------------------------------

class _JobPreviewSheet extends StatelessWidget {
  final PublicJob job;
  final DateTime now;
  const _JobPreviewSheet({required this.job, required this.now});

  @override
  Widget build(BuildContext context) {
    final u = urgencyOf(job.scheduledAt, now);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                StatusChip(urgencyLabel(u), urgencyColor(u)),
                const SizedBox(width: 8),
                Text(countdown(job.scheduledAt, now),
                    style: TextStyle(color: urgencyColor(u), fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 12),
              Text(serviceName(job.service),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              InfoRow(Icons.access_time, 'Thời gian', dateTime(job.scheduledAt)),
              InfoRow(Icons.hourglass_bottom, 'Thời lượng', hours(job.durationHours)),
              InfoRow(Icons.location_on_outlined, 'Khu vực', job.area),
              InfoRow(Icons.payments_outlined, 'Thù lao', money(job.price)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12)),
                child: const Row(children: [
                  Icon(Icons.lock_outline, size: 18, color: AppColors.primaryDark),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        'Địa chỉ và thông tin khách hàng chỉ hiển thị sau khi bạn đăng nhập và nhận việc.',
                        style: TextStyle(fontSize: 13)),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, UrgentJobsAction.login),
                child: const Text('ĐĂNG NHẬP ĐỂ NHẬN VIỆC'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, UrgentJobsAction.register),
                child: const Text('CHƯA CÓ TÀI KHOẢN? ĐĂNG KÝ'),
              ),
            ]),
      ),
    );
  }
}
