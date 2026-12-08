import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/wallet_tx.dart';
import '../../services/repository.dart';
import '../../services/session.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Ví & thu nhập – dùng chung cho Agent (hoa hồng) và Tasker (thu nhập việc).
class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    final isAgent = me.role == UserRole.agent;
    return Scaffold(
      appBar: AppBar(title: Text(isAgent ? 'Hoa hồng' : 'Thu nhập')),
      body: StreamBuilder<List<WalletTx>>(
        stream: context.read<Repository>().watchTransactions(me.uid),
        builder: (context, snap) {
          final txs = snap.data ?? [];
          final now = DateTime.now();
          final thisMonth = txs
              .where((t) => t.createdAt.month == now.month && t.createdAt.year == now.year)
              .fold<num>(0, (s, t) => s + (t.amount > 0 ? t.amount : 0));
          final weekStart = DateTime(now.year, now.month, now.day)
              .subtract(Duration(days: now.weekday - 1));
          final thisWeek = txs
              .where((t) => !t.createdAt.isBefore(weekStart))
              .fold<num>(0, (s, t) => s + (t.amount > 0 ? t.amount : 0));

          return ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient:
                    const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Số dư ví', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(money(me.balance),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                Row(children: [
                  _mini('Tuần này', money(thisWeek)),
                  _mini('Tháng này', money(thisMonth)),
                ]),
              ]),
            ),
            const SizedBox(height: 20),
            const Text('Lịch sử giao dịch',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 10),
            if (snap.hasError) EmptyView(icon: Icons.error_outline, text: '${snap.error}'),
            if (!snap.hasData && !snap.hasError)
              const Center(child: CircularProgressIndicator()),
            if (snap.hasData && txs.isEmpty)
              const EmptyView(icon: Icons.receipt_long_outlined, text: 'Chưa có giao dịch'),
            ...txs.map((t) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          (t.amount >= 0 ? AppColors.green : AppColors.red).withValues(alpha: 0.12),
                      child: Icon(t.amount >= 0 ? Icons.south_west : Icons.north_east,
                          color: t.amount >= 0 ? AppColors.green : AppColors.red),
                    ),
                    title: Text(t.typeLabel),
                    subtitle: Text('${t.note}\n${dateTime(t.createdAt)}'),
                    isThreeLine: true,
                    trailing: Text('${t.amount >= 0 ? '+' : ''}${money(t.amount)}',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.amount >= 0 ? AppColors.green : AppColors.red)),
                  ),
                )),
          ]);
        },
      ),
    );
  }

  Widget _mini(String label, String value) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(value,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ]),
      );
}
