import 'package:flutter/material.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import '../widgets/admin_brand_badges.dart';

class ProfitLossReportScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const ProfitLossReportScreen({super.key, required this.api, required this.state});

  @override
  State<ProfitLossReportScreen> createState() => _ProfitLossReportScreenState();
}

class _ProfitLossReportScreenState extends State<ProfitLossReportScreen> {
  String _preset = 'TODAY';
  DateTimeRange? _customRange;
  Map<String, dynamic> _report = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime _bdNow() => DateTime.now().toUtc().add(const Duration(hours: 6));

  Future<void> _pickCustom() async {
    final res = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _customRange,
    );
    if (res != null) {
      setState(() {
        _customRange = res;
        _preset = 'CUSTOM';
      });
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    String? from;
    String? to;
    final now = _bdNow();
    if (_preset == 'TODAY') {
      from = _fmtDate(now);
      to = _fmtDate(now);
    } else if (_preset == '7D') {
      from = _fmtDate(now.subtract(const Duration(days: 6)));
      to = _fmtDate(now);
    } else if (_preset == 'MONTH') {
      from = _fmtDate(DateTime(now.year, now.month, 1));
      to = _fmtDate(now);
    } else if (_preset == 'CUSTOM' && _customRange != null) {
      from = _fmtDate(_customRange!.start);
      to = _fmtDate(_customRange!.end);
    }
    try {
      _report = await widget.api.getProfitLossReport(from: from, to: to);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final breakdown = _report['breakdown'] is List ? List<dynamic>.from(_report['breakdown']) : [];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.state.t('লাভ-ক্ষতি ও আয় রিপোর্ট (P&L)', 'Profit & Loss Report')),
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: AdminColors.headerGradient)),
        foregroundColor: Colors.white,
        actions: [
          IconButton(tooltip: 'Custom Date', icon: const Icon(Icons.date_range_rounded), onPressed: _pickCustom),
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                {'k': 'TODAY', 'l': widget.state.t('আজকে', 'Today')},
                {'k': '7D', 'l': widget.state.t('গত ৭ দিন', 'Last 7 Days')},
                {'k': 'MONTH', 'l': widget.state.t('এই মাস', 'This Month')},
                {'k': 'ALL', 'l': widget.state.t('সব সময়', 'All Time')},
              ].map((p) {
                final k = p['k']!;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    selected: _preset == k,
                    label: Text(p['l']!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    onSelected: (_) { setState(() => _preset = k); _load(); },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          childAspectRatio: 1.55,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          children: [
                            _kpiCard(widget.state.t('মোট বিক্রি (Gross)', 'Total Gross Sales'), widget.state.bdt(_report['totalGrossMinor'] ?? 0), '${toIntSafe(_report['totalOrdersCount'])} orders', const [Color(0xFF1546C8), Color(0xFF0EA5E9)]),
                            _kpiCard(widget.state.t('নিট আয় / কালেকশন', 'Net User Paid'), widget.state.bdt(_report['totalNetPaidMinor'] ?? 0), 'After discounts', const [Color(0xFF059669), Color(0xFF10B981)]),
                            _kpiCard(widget.state.t('মোট কমিশন ও ডিসকাউন্ট', 'Discounts & Comm.'), widget.state.bdt(_report['totalDiscountsMinor'] ?? 0), '+${toIntSafe(_report['totalCoinsGiven'])} Coins', const [Color(0xFFEA580C), Color(0xFFF59E0B)]),
                            _kpiCard(widget.state.t('মোট ব্যালেন্স ইনফ্লো', 'Balance Inflow'), widget.state.bdt(_report['totalBalanceInflowMinor'] ?? 0), 'Add Bal + Send', const [Color(0xFF6D28D9), Color(0xFFA855F7)]),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                _infoRow(widget.state.t('বাতিল ও রিফান্ড (${toIntSafe(_report['cancelledCount'])})', 'Cancelled & Refunded (${toIntSafe(_report['cancelledCount'])})'), widget.state.bdt(_report['cancelledRefundedMinor'] ?? 0), Colors.redAccent),
                                const Divider(height: 16),
                                _infoRow(widget.state.t('পেন্ডিং এসক্রো হোল্ড', 'Pending Escrow Held'), widget.state.bdt(_report['pendingEscrowMinor'] ?? 0), Colors.orange),
                                const Divider(height: 16),
                                _infoRow(widget.state.t('মোট বাকি (মাইনাস ব্যালেন্স)', 'Total User Minus Due'), '-${widget.state.bdt(_report['totalMinusDueMinor'] ?? 0)}', Colors.redAccent),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(widget.state.t('সার্ভিস অনুযায়ী বিস্তারিত হিসাব', 'Breakdown by Service'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 10),
                        if (breakdown.isEmpty)
                          Card(child: Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(widget.state.t('এই সময়ে কোনো সম্পন্ন অর্ডার নেই', 'No completed orders in this period')))))
                        else
                          ...breakdown.map((raw) {
                            final r = Map<String, dynamic>.from(raw);
                            final tp = r['order_type']?.toString() ?? '';
                            final disc = toIntSafe(r['offer_disc_minor']) + toIntSafe(r['member_disc_minor']);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: AdminProviderBadge(provider: tp, orderType: tp, size: 44),
                                title: Text('$tp (${toIntSafe(r['count'])} টি)', style: const TextStyle(fontWeight: FontWeight.w900)),
                                subtitle: Text('Gross: ${widget.state.bdt(r['gross_minor'])} | Disc/Comm: -${widget.state.bdt(disc)}'),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(widget.state.bdt(r['net_paid_minor']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AdminColors.emerald)),
                                    const Text('Net Paid', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String val, String sub, List<Color> colors) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors), borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: colors.first.withAlpha(75), blurRadius: 10, offset: const Offset(0, 4))]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            FittedBox(child: Text(val, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900))),
            const SizedBox(height: 3),
            Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
          ],
        ),
      );

  Widget _infoRow(String k, String v, Color c) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)), Text(v, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: c))]);
}
