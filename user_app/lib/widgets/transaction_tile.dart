import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/wallet_models.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';
import 'receipt_dialog.dart';

class TransactionTile extends StatelessWidget {
  final TransactionItem item;
  const TransactionTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final isTopup = item.txType == 'TOPUP_SANDBOX';
    final amountText = NumberFormat('#,##0.00').format(item.amountMajor);
    final dateText = DateFormat('dd MMM yyyy, hh:mm a').format(item.createdAt.toLocal());

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () => showDialog(
          context: context,
          builder: (_) => ReceiptDialog(item: item),
        ),
        leading: CircleAvatar(
          backgroundColor: (isTopup ? AppTheme.positiveGreen : AppTheme.primaryIndigo)
              .withOpacity(0.15),
          child: Icon(
            isTopup ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
            color: isTopup ? AppTheme.positiveGreen : AppTheme.primaryIndigo,
          ),
        ),
        title: Text(
          item.recipientName,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '$dateText${item.recipientPhone.isNotEmpty ? ' • ${item.recipientPhone}' : ''}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${isTopup ? '+' : '-'} ৳ $amountText',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isTopup ? AppTheme.positiveGreen : null,
              ),
            ),
            const SizedBox(height: 4),
            StatusBadge(status: item.status),
          ],
        ),
      ),
    );
  }
}
