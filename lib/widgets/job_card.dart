import 'package:flutter/material.dart';

import '../models/job.dart';
import '../theme.dart';
import 'common.dart';

/// Thẻ công việc giống danh sách việc của bTaskee Partner.
class JobCard extends StatelessWidget {
  final Job job;
  final VoidCallback? onTap;
  final bool showTasker;
  const JobCard({super.key, required this.job, this.onTap, this.showTasker = true});

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(serviceName(job.service),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                StatusChip.job(job.status),
              ]),
              const SizedBox(height: 10),
              _line(Icons.access_time,
                  '${dateTime(job.scheduledAt)} · ${job.durationHours.toStringAsFixed(job.durationHours % 1 == 0 ? 0 : 1)} giờ'),
              _line(Icons.location_on_outlined, job.address),
              if (showTasker && job.taskerName != null)
                _line(Icons.person_outline, 'Tasker: ${job.taskerName}'),
              const Divider(height: 20),
              Row(children: [
                const Text('Thù lao', style: TextStyle(color: AppColors.grey)),
                const Spacer(),
                Text(money(job.price),
                    style: const TextStyle(
                        color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ]),
          ),
        ),
      );

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: AppColors.grey),
          const SizedBox(width: 8),
          Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
      );
}
