import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/job.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/job_card.dart';
import 'agent_job_detail_screen.dart';
import 'create_job_screen.dart';

class AgentJobsScreen extends StatefulWidget {
  const AgentJobsScreen({super.key});
  @override
  State<AgentJobsScreen> createState() => _AgentJobsScreenState();
}

class _AgentJobsScreenState extends State<AgentJobsScreen> {
  JobStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý công việc')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tạo việc'),
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const CreateJobScreen())),
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              _chip(null, 'Tất cả'),
              ...JobStatus.values.map((s) => _chip(s, jobStatusLabel(s))),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Job>>(
            stream: context.read<Repository>().watchJobsOfAgent(me.uid),
            builder: (context, snap) {
              if (snap.hasError) {
                return EmptyView(icon: Icons.error_outline, text: '${snap.error}');
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final jobs =
                  snap.data!.where((j) => _filter == null || j.status == _filter).toList();
              if (jobs.isEmpty) {
                return const EmptyView(
                    icon: Icons.assignment_outlined, text: 'Chưa có công việc nào');
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                itemCount: jobs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => JobCard(
                  job: jobs[i],
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => AgentJobDetailScreen(jobId: jobs[i].id))),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _chip(JobStatus? s, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == s,
          selectedColor: AppColors.primary.withValues(alpha: 0.18),
          onSelected: (_) => setState(() => _filter = s),
        ),
      );
}
