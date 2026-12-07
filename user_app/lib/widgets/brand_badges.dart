import 'package:flutter/material.dart';
import '../core/app_state.dart';

class ProviderLogoBadge extends StatelessWidget {
  final String provider;
  final String orderType;
  final double size;

  const ProviderLogoBadge({
    super.key,
    required this.provider,
    required this.orderType,
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final p = provider.toLowerCase();
    final t = orderType.toUpperCase();

    Color bg = AppColors.primaryBlue;
    Color bg2 = AppColors.emerald;
    IconData icon = Icons.bolt_rounded;
    String tag = '';

    if (p.contains('bkash')) {
      bg = const Color(0xFFE2136E);
      bg2 = const Color(0xFFB50B56);
      icon = Icons.send_rounded;
      tag = 'bKash';
    } else if (p.contains('nagad')) {
      bg = const Color(0xFFF36B1C);
      bg2 = const Color(0xFFD1261E);
      icon = Icons.local_fire_department_rounded;
      tag = 'Nagad';
    } else if (t == 'SHOP' || p.contains('shop')) {
      bg = const Color(0xFF0EA66C);
      bg2 = const Color(0xFF067A4F);
      icon = Icons.shopping_bag_rounded;
      tag = 'Shop';
    } else if (t == 'ADD_BALANCE' || t == 'ADMIN_RECEIVE' || p.contains('admin')) {
      bg = const Color(0xFF0E49B5);
      bg2 = const Color(0xFF1E88E5);
      icon = Icons.account_balance_wallet_rounded;
      tag = 'Add';
    } else if (t == 'TRANSFER_OUT' || t == 'TRANSFER_IN') {
      bg = const Color(0xFF5E35B1);
      bg2 = const Color(0xFF3949AB);
      icon = Icons.swap_horiz_rounded;
      tag = 'Trx';
    } else if (p.contains('gp') || p.contains('grameen')) {
      bg = const Color(0xFF0078D7);
      bg2 = const Color(0xFF00A4EF);
      icon = Icons.signal_cellular_alt_rounded;
      tag = 'GP';
    } else if (p.contains('robi')) {
      bg = const Color(0xFFE31837);
      bg2 = const Color(0xFFB3122A);
      icon = Icons.cell_tower_rounded;
      tag = 'Robi';
    } else if (p.contains('airtel')) {
      bg = const Color(0xFFD9001B);
      bg2 = const Color(0xFFFF3B30);
      icon = Icons.wifi_tethering_rounded;
      tag = 'Airtel';
    } else if (p.contains('banglalink') || p == 'bl') {
      bg = const Color(0xFFF47920);
      bg2 = const Color(0xFFE65100);
      icon = Icons.cell_wifi_rounded;
      tag = 'BL';
    } else if (p.contains('teletalk') || p == 'tt') {
      bg = const Color(0xFF1B9E4B);
      bg2 = const Color(0xFF2E7D32);
      icon = Icons.network_cell_rounded;
      tag = 'TT';
    } else if (p.contains('skitto')) {
      bg = const Color(0xFF7B2CBF);
      bg2 = const Color(0xFF9D4EDD);
      icon = Icons.flash_on_rounded;
      tag = 'Skitto';
    } else if (t == 'OFFER') {
      bg = const Color(0xFFFF6D00);
      bg2 = const Color(0xFFE65100);
      icon = Icons.local_offer_rounded;
      tag = 'Offer';
    } else if (t == 'MEMBERSHIP' || p.contains('membership')) {
      bg = const Color(0xFF6D28D9);
      bg2 = const Color(0xFFC026D3);
      icon = Icons.workspace_premium_rounded;
      tag = 'VIP';
    } else if (t == 'WITHDRAWAL') {
      bg = const Color(0xFFD97706);
      bg2 = const Color(0xFFB45309);
      icon = Icons.monetization_on_rounded;
      tag = 'Coin';
    } else {
      tag = provider.isNotEmpty ? provider.substring(0, provider.length > 4 ? 4 : provider.length) : 'AB';
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [bg, bg2]),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [BoxShadow(color: bg.withAlpha(75), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: size * 0.44),
          if (tag.isNotEmpty)
            Text(
              tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900, height: 1.1),
            ),
        ],
      ),
    );
  }
}
