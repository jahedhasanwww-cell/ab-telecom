import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/app_theme.dart';
import '../models/wallet_models.dart';

class BalanceCard extends StatelessWidget {
  final WalletBalance? balance;
  final bool loading;

  const BalanceCard({super.key, required this.balance, this.loading = false});

  @override
  Widget build(BuildContext context) {
    final available = balance?.availableMajor ?? 0.0;
    final hold = balance?.pendingHoldMajor ?? 0.0;
    final formatted = NumberFormat('#,##0.00').format(available);
    final holdFormatted = NumberFormat('#,##0.00').format(hold);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryNavy, AppTheme.accentPurple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryNavy.withOpacity(0.28),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'current_balance'.tr(),
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 8),
          loading
              ? const SizedBox(
                  height: 36,
                  width: 36,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                )
              : Text(
                  '৳ $formatted',
                  style: TextStyle(
                    color: available > 0 ? const Color(0xFF81F4B3) : Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                  ),
                ),
          if (hold > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.pendingAmber.withOpacity(0.22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${'pending_hold'.tr()}: ৳ $holdFormatted',
                style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
