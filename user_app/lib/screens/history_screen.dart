import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/wallet_models.dart';
import '../widgets/transaction_tile.dart';

class HistoryScreen extends StatelessWidget {
  final List<TransactionItem> transactions;
  final Future<void> Function() onRefresh;

  const HistoryScreen({
    super.key,
    required this.transactions,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) {
      return Center(child: Text('no_transactions'.tr()));
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: transactions.length,
        itemBuilder: (_, idx) => TransactionTile(item: transactions[idx]),
      ),
    );
  }
}
