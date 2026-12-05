import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/wallet_models.dart';
import 'status_badge.dart';

class ReceiptDialog extends StatelessWidget {
  final TransactionItem item;
  const ReceiptDialog({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final amountText = NumberFormat('#,##0.00').format(item.amountMajor);
    final feeText = NumberFormat('#,##0.00').format(item.feeMinor / 100.0);
    final dateText = DateFormat('dd MMM yyyy, hh:mm a').format(item.createdAt.toLocal());

    return AlertDialog(
      title: const Text('ডিজিটাল রিসিট / Receipt'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: StatusBadge(status: item.status)),
          const SizedBox(height: 14),
          _row('প্রাপক', item.recipientName),
          if (item.recipientPhone.isNotEmpty) _row('নম্বর', item.recipientPhone),
          _row('পরিমাণ', '৳ $amountText'),
          _row('সার্ভিস ফি', '৳ $feeText'),
          _row('তারিখ', dateText),
          _row('ট্রানজেকশন আইডি', item.id.length > 12 ? '${item.id.substring(0, 12)}...' : item.id),
          if (item.rejectionReason != null) ...[
            const Divider(height: 18),
            Text('বাতিলের কারণ: ${item.rejectionReason}', style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: item.id));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('ট্রানজেকশন আইডি কপি করা হয়েছে')),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('ID কপি'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('বন্ধ করুন'),
        ),
      ],
    );
  }

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(color: Colors.grey)),
          const SizedBox(width: 8),
          Flexible(child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}
