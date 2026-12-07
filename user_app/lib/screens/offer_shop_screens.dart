import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/brand_badges.dart';
import '../widgets/request_animation_dialog.dart';

Color parseHexColor(String? hex, Color fallback) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceAll('#', '');
  if (clean.length == 6) {
    final parsed = int.tryParse('FF$clean', radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return fallback;
}

class OfferOperatorsScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const OfferOperatorsScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<OfferOperatorsScreen> createState() => _OfferOperatorsScreenState();
}

class _OfferOperatorsScreenState extends State<OfferOperatorsScreen> {
  List<dynamic> _operators = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _operators = await widget.api.getOperators(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('অফার — অপারেটর সিলেক্ট করুন', 'Offer — Select Operator')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _operators.isEmpty
              ? Center(child: Text(widget.state.t('অ্যাডমিন এখনো কোনো অপারেটর যুক্ত করেননি', 'No operators available yet')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: 0.90, crossAxisSpacing: 12, mainAxisSpacing: 12),
                    itemCount: _operators.length,
                    itemBuilder: (_, i) {
                      final op = Map<String, dynamic>.from(_operators[i]);
                      final color = parseHexColor(op['brand_color']?.toString(), AppColors.primaryBlue);
                      final logoUrl = op['logo_url']?.toString() ?? '';
                      final count = toIntSafe(op['offer_count']);
                      final opName = op['name']?.toString() ?? 'OP';
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferListScreen(api: widget.api, state: widget.state, operatorItem: op, onSuccessRefresh: widget.onSuccessRefresh))),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cardBorder(context, color), width: 1.3), boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 10, offset: const Offset(0, 4))]),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (logoUrl.isNotEmpty)
                                ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 46, height: 46, child: buildDynamicImage(logoUrl, fit: BoxFit.contain, fallback: ProviderLogoBadge(provider: opName, orderType: 'OFFER', size: 46))))
                              else
                                ProviderLogoBadge(provider: opName, orderType: 'OFFER', size: 46),
                              const SizedBox(height: 8),
                              Text(opName, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                              Text('$count offers', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class OfferListScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final Map<String, dynamic> operatorItem;
  final VoidCallback onSuccessRefresh;
  const OfferListScreen({super.key, required this.api, required this.state, required this.operatorItem, required this.onSuccessRefresh});

  @override
  State<OfferListScreen> createState() => _OfferListScreenState();
}

class _OfferListScreenState extends State<OfferListScreen> {
  final _searchCtrl = TextEditingController();
  final _tabs = ['All', 'Minutes', 'Internet', 'Bundles', 'Call Rate'];
  String _selectedTab = 'All';
  bool _sortLowToHigh = false;
  bool _loading = true;
  List<dynamic> _offers = [];
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.getOffers(operatorId: widget.operatorItem['id']?.toString(), type: _selectedTab, search: _searchCtrl.text.trim());
      if (_sortLowToHigh) list.sort((a, b) => toIntSafe(a['sell_price_minor']).compareTo(toIntSafe(b['sell_price_minor'])));
      _offers = list;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Map<String, int> _calcOfferBreakdown(Map<String, dynamic> offer) {
    final priceMinor = toIntSafe(offer['price_minor']);
    final offerDiscMinor = toIntSafe(offer['discount_minor']);
    final sellMinor = toIntSafe(offer['sell_price_minor'], (priceMinor - offerDiscMinor).clamp(100, 99999999));
    final level = (widget.state.user['membershipLevel']?.toString() ?? 'PREMIUM').toUpperCase();
    final offerPct = toDoubleSafe(widget.state.user['offerCommissionPct']);
    final extraFlat = toIntSafe(widget.state.user['offerExtraDiscountMinor']);
    int offerExtra = 0;
    if (offer['extra_commission_json'] is Map) offerExtra = toIntSafe((offer['extra_commission_json'] as Map)[level]);
    final pctComm = ((sellMinor * offerPct) / 100.0).round();
    final memberDisc = extraFlat + offerExtra + pctComm;
    final finalCost = (sellMinor - memberDisc).clamp(100, sellMinor);
    return {'regular': priceMinor, 'offerDisc': offerDiscMinor, 'memberDisc': memberDisc, 'finalCost': finalCost};
  }

  void _openBuySheet(Map<String, dynamic> offer) {
    final phoneCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    bool busy = false;
    final br = _calcOfferBreakdown(offer);
    final coins = toIntSafe(offer['coin_reward']);
    final level = (widget.state.user['membershipLevel']?.toString() ?? 'PREMIUM').toUpperCase();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [ProviderLogoBadge(provider: widget.operatorItem['name']?.toString() ?? 'Offer', orderType: 'OFFER', size: 42), const SizedBox(width: 12), Expanded(child: Text(offer['name']?.toString() ?? '', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)))]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(18), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.primaryBlue.withAlpha(70))),
                  child: Column(
                    children: [
                      _bRow(widget.state.t('রেগুলার মূল্য', 'Regular Price'), widget.state.formatBdt(br['regular'])),
                      if (br['offerDisc']! > 0) _bRow(widget.state.t('অফার ডিসকাউন্ট', 'Offer Discount'), '-${widget.state.formatBdt(br['offerDisc'])}', color: Colors.deepOrange),
                      if (br['memberDisc']! > 0) _bRow('$level ${widget.state.t("মেম্বারশিপ ডিসকাউন্ট", "Member Discount")}', '-${widget.state.formatBdt(br['memberDisc'])}', color: AppColors.emerald),
                      if (coins > 0) _bRow(widget.state.t('কয়েন বোনাস', 'Coin Reward'), '+$coins Coins', color: Colors.amber.shade700),
                      const Divider(height: 16),
                      _bRow(widget.state.t('আপনার মোট খরচ', 'Final Payable Cost'), widget.state.formatBdt(br['finalCost']), bold: true, color: AppColors.primaryBlue),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('গ্রাহকের ১১ ডিজিটের মোবাইল নম্বর', 'Customer 11-Digit Number'), hintText: '01XXXXXXXXX', prefixIcon: const Icon(Icons.phone_android), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
                const SizedBox(height: 12),
                TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('আপনার PIN কোড', 'Your PIN Code'), prefixIcon: const Icon(Icons.key_rounded), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    icon: const Icon(Icons.shopping_cart_checkout_rounded),
                    onPressed: busy
                        ? null
                        : () async {
                            if (!isValidElevenDigitPhone(phoneCtrl.text)) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন', 'Enter exact 11-digit number')), backgroundColor: Colors.red));
                              return;
                            }
                            if (busy) return;
                            setS(() => busy = true);
                            final res = await executeAnimatedRequest(
                              context: context,
                              api: widget.api,
                              state: widget.state,
                              title: widget.state.t('অফার অর্ডার রিকোয়েস্ট', 'Offer Order'),
                              subtitle: '${offer['name']} • ${phoneCtrl.text.trim()} • ${widget.state.formatBdt(br['finalCost'])}',
                              accentColor: Colors.deepOrange,
                              action: () => widget.api.buyOffer(offerId: offer['id'].toString(), targetPhone: phoneCtrl.text.trim(), pin: pinCtrl.text.trim()),
                            );
                            if (ctx.mounted) setS(() => busy = false);
                            if (res != null) {
                              widget.onSuccessRefresh();
                              if (ctx.mounted) Navigator.pop(ctx);
                            }
                          },
                    label: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)) : Text('${widget.state.t("কিনুন / অর্ডার করুন", "Buy Now")} • ${widget.state.formatBdt(br['finalCost'])}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bRow(String k, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: TextStyle(fontSize: bold ? 14 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)), Text(v, style: TextStyle(fontSize: bold ? 16 : 13.5, fontWeight: FontWeight.w900, color: color))]),
      );

  @override
  Widget build(BuildContext context) {
    final opColor = parseHexColor(widget.operatorItem['brand_color']?.toString(), AppColors.primaryBlue);
    final opName = widget.operatorItem['name']?.toString() ?? 'Offer';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Container(
          height: 40,
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [Text(opName, style: TextStyle(color: opColor, fontWeight: FontWeight.w900, fontSize: 13)), const SizedBox(width: 8), Expanded(child: TextField(controller: _searchCtrl, style: const TextStyle(color: Colors.black87, fontSize: 14), decoration: const InputDecoration(hintText: 'Search offer...', border: InputBorder.none, isDense: true), onSubmitted: (_) => _load())), InkWell(onTap: _load, child: const Icon(Icons.search, color: AppColors.primaryBlue, size: 20))]),
        ),
        actions: [IconButton(tooltip: 'Sort by price', icon: Icon(_sortLowToHigh ? Icons.sort_rounded : Icons.filter_list_rounded), onPressed: () { setState(() => _sortLowToHigh = !_sortLowToHigh); _load(); })],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: SizedBox(
            height: 44,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: _tabs.length,
              itemBuilder: (_, i) {
                final tab = _tabs[i];
                final active = _selectedTab == tab;
                return GestureDetector(
                  onTap: () { setState(() => _selectedTab = tab); _load(); },
                  child: Container(alignment: Alignment.center, margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 6), padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: active ? Colors.white : Colors.white.withAlpha(32), borderRadius: BorderRadius.circular(20)), child: Text(tab, style: TextStyle(color: active ? AppColors.primaryBlue : Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
                );
              },
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _offers.isEmpty
              ? Center(child: Text(widget.state.t('এই অপারেটরে এখনো কোনো অফার অ্যাড করা হয়নি', 'No offers added by Admin yet')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _offers.length,
                    itemBuilder: (_, i) {
                      final f = Map<String, dynamic>.from(_offers[i]);
                      final id = f['id'].toString();
                      final isExp = _expanded.contains(id);
                      final br = _calcOfferBreakdown(f);
                      final totalSave = br['offerDisc']! + br['memberDisc']!;
                      final coinReward = toIntSafe(f['coin_reward']);
                      final days = toIntSafe(f['validity_days'], 30);

                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _openBuySheet(f),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.cardBorder(context, opColor), width: 1.2), boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 10, offset: const Offset(0, 4))]),
                          child: Column(
                            children: [
                              if (totalSave > 0)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF5C6BC0), AppColors.primaryBlue]), borderRadius: BorderRadius.only(topRight: Radius.circular(15), bottomLeft: Radius.circular(14))),
                                      child: Text(br['memberDisc']! > 0 ? 'Save ${widget.state.formatBdt(totalSave)} (Member -${widget.state.formatBdt(br['memberDisc'])})' : 'Discount: ${widget.state.formatBdt(totalSave)}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ProviderLogoBadge(provider: opName, orderType: 'OFFER', size: 46),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(f['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                          const SizedBox(height: 4),
                                          Text('Regular: ${widget.state.formatBdt(br['regular'])}', style: const TextStyle(color: Colors.deepOrange, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3), decoration: BoxDecoration(color: const Color(0xFF5C6BC0).withAlpha(38), borderRadius: BorderRadius.circular(10)), child: Text(f['offer_type']?.toString() ?? '', style: const TextStyle(color: Color(0xFF7986CB), fontSize: 11, fontWeight: FontWeight.w700))),
                                              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.grey.withAlpha(32), borderRadius: BorderRadius.circular(10)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.schedule, size: 13, color: AppColors.primaryBlue), const SizedBox(width: 4), Text('$days days', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))])),
                                              if (coinReward > 0) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.amber.withAlpha(36), borderRadius: BorderRadius.circular(10)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.monetization_on_rounded, size: 14, color: Colors.amber), const SizedBox(width: 3), Text('+$coinReward', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5))])),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), onPressed: () => _openBuySheet(f), child: Text('Buy ${widget.state.formatBdt(br['finalCost'])}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
                                        InkWell(onTap: () => setState(() => isExp ? _expanded.remove(id) : _expanded.add(id)), child: Padding(padding: const EdgeInsets.all(4), child: Icon(isExp ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: AppColors.primaryBlue))),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (isExp)
                                Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(18), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16))), child: Text((f['description']?.toString().isNotEmpty == true) ? f['description'].toString() : widget.state.t('সব নম্বরে প্রযোজ্য। কার্ডে ক্লিক করে সরাসরি অর্ডার করুন।', 'Applicable on eligible numbers. Tap card to buy.'), style: const TextStyle(fontSize: 12.5))),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class MyShopScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const MyShopScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<MyShopScreen> createState() => _MyShopScreenState();
}

class _MyShopScreenState extends State<MyShopScreen> {
  List<dynamic> _products = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _products = await widget.api.getShopProducts(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _products.where((p) => (p['name']?.toString() ?? '').toLowerCase().contains(_search.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('মাই শপ (My Shop)', 'My Shop')), backgroundColor: AppColors.deepNavy, foregroundColor: Colors.white),
      body: Column(
        children: [
          Padding(padding: const EdgeInsets.all(14), child: TextField(onChanged: (v) => setState(() => _search = v), decoration: InputDecoration(hintText: widget.state.t('প্রোডাক্ট খুঁজুন...', 'Search products...'), prefixIcon: const Icon(Icons.search_rounded), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)))),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.storefront_outlined, size: 64, color: Colors.grey.shade400), const SizedBox(height: 10), Text(widget.state.t('এখনো কোনো প্রোডাক্ট অ্যাড করা হয়নি', 'No products listed yet'), style: TextStyle(color: Colors.grey.shade600))]))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.65, crossAxisSpacing: 12, mainAxisSpacing: 12),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final p = Map<String, dynamic>.from(filtered[i]);
                            final img = p['image_url']?.toString() ?? '';
                            final coin = toIntSafe(p['coin_reward']);
                            final stock = toIntSafe(p['stock']);
                            final regMinor = toIntSafe(p['price_minor']);
                            final discMinor = toIntSafe(p['discount_minor']);
                            final sellMinor = toIntSafe(p['sell_price_minor'], (regMinor - discMinor).clamp(100, regMinor));
                            return InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(api: widget.api, state: widget.state, product: p, onSuccessRefresh: widget.onSuccessRefresh))),
                              child: Container(
                                decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cardBorder(context, AppColors.emerald), width: 1.2), boxShadow: [BoxShadow(color: Colors.black.withAlpha(16), blurRadius: 10, offset: const Offset(0, 4))]),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(17)), child: img.isNotEmpty ? buildDynamicImage(img, fit: BoxFit.cover, fallback: _placeholder()) : _placeholder()),
                                          if (discMinor > 0) Positioned(top: 8, left: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)), child: Text('-${widget.state.formatBdt(discMinor)}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)))),
                                          if (coin > 0) Positioned(top: 8, right: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.black.withAlpha(170), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.monetization_on_rounded, color: Colors.amber, size: 13), const SizedBox(width: 3), Text('+$coin', style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.w800))]))),
                                        ],
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p['name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                          const SizedBox(height: 5),
                                          Row(children: [Text(widget.state.formatBdt(sellMinor), style: const TextStyle(color: AppColors.emerald, fontWeight: FontWeight.w900, fontSize: 15)), if (discMinor > 0) ...[const SizedBox(width: 6), Text(widget.state.formatBdt(regMinor), style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500, decoration: TextDecoration.lineThrough))]]),
                                          Text('Stock: $stock', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(color: AppColors.primaryBlue.withAlpha(24), child: const Center(child: Icon(Icons.shopping_bag_rounded, size: 46, color: AppColors.primaryBlue)));
}

class ProductDetailScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final Map<String, dynamic> product;
  final VoidCallback onSuccessRefresh;
  const ProductDetailScreen({super.key, required this.api, required this.state, required this.product, required this.onSuccessRefresh});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _phoneCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  int _qty = 1;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _phoneCtrl.text = widget.state.user['phone']?.toString() ?? '';
  }

  Future<void> _order() async {
    if (!isValidElevenDigitPhone(_phoneCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের যোগাযোগের নম্বর দিন', 'Enter exact 11-digit phone number')), backgroundColor: Colors.red));
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    final res = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: widget.state.t('মাই শপ অর্ডার', 'My Shop Order'),
      subtitle: '${widget.product['name']} (x$_qty) • ${_phoneCtrl.text.trim()}',
      accentColor: AppColors.emerald,
      action: () => widget.api.buyShopProduct(productId: widget.product['id'].toString(), quantity: _qty, deliveryPhone: _phoneCtrl.text.trim(), deliveryAddress: _addrCtrl.text.trim(), pin: _pinCtrl.text.trim()),
    );
    if (mounted) {
      setState(() => _loading = false);
      if (res != null) {
        widget.onSuccessRefresh();
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final img = p['image_url']?.toString() ?? '';
    final regUnit = toIntSafe(p['price_minor']);
    final discUnit = toIntSafe(p['discount_minor']);
    final shopPct = toDoubleSafe(widget.state.user['shopCommissionPct']);
    final level = (widget.state.user['membershipLevel']?.toString() ?? 'PREMIUM').toUpperCase();
    final coinReward = toIntSafe(p['coin_reward']);

    final grossMinor = regUnit * _qty;
    final prodDisc = discUnit * _qty;
    final afterProdDisc = (grossMinor - prodDisc).clamp(100, grossMinor);
    final memberDisc = ((afterProdDisc * shopPct) / 100.0).round();
    final finalCost = (afterProdDisc - memberDisc).clamp(100, afterProdDisc);

    return Scaffold(
      appBar: AppBar(title: Text(p['name']?.toString() ?? 'Product'), backgroundColor: AppColors.deepNavy, foregroundColor: Colors.white),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 220, child: img.isNotEmpty ? buildDynamicImage(img, fit: BoxFit.cover) : Container(color: AppColors.primaryBlue.withAlpha(24), child: const Icon(Icons.shopping_bag_rounded, size: 64, color: AppColors.primaryBlue)))),
          const SizedBox(height: 16),
          Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(p['description']?.toString() ?? '', style: const TextStyle(fontSize: 14.5, height: 1.5)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.emerald.withAlpha(20), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.emerald.withAlpha(80))),
            child: Column(
              children: [
                _pRow(widget.state.t('রেগুলার মূল্য (x$_qty)', 'Regular Price (x$_qty)'), widget.state.formatBdt(grossMinor)),
                if (prodDisc > 0) _pRow(widget.state.t('প্রোডাক্ট ডিসকাউন্ট', 'Product Discount'), '-${widget.state.formatBdt(prodDisc)}', color: Colors.deepOrange),
                if (memberDisc > 0) _pRow('$level ${widget.state.t("মেম্বারশিপ ছাড়", "Member Discount")} ($shopPct%)', '-${widget.state.formatBdt(memberDisc)}', color: AppColors.emerald),
                if (coinReward > 0) _pRow(widget.state.t('কয়েন বোনাস', 'Coin Reward'), '+${coinReward * _qty} Coins', color: Colors.amber.shade700),
                const Divider(height: 14),
                _pRow(widget.state.t('চূড়ান্ত মূল্য', 'Final Payable'), widget.state.formatBdt(finalCost), bold: true, color: AppColors.emerald),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(widget.state.t('পরিমাণ (Quantity)', 'Quantity'), style: const TextStyle(fontWeight: FontWeight.w700)), Row(children: [IconButton.outlined(icon: const Icon(Icons.remove), onPressed: _qty > 1 ? () => setState(() => _qty--) : null), Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))), IconButton.outlined(icon: const Icon(Icons.add), onPressed: () => setState(() => _qty++))])]),
          const SizedBox(height: 12),
          TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('যোগাযোগের ১১ ডিজিট নম্বর', 'Delivery 11-Digit Phone'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 10),
          TextField(controller: _addrCtrl, maxLines: 2, decoration: InputDecoration(labelText: widget.state.t('ডেলিভারি ঠিকানা / নোট', 'Delivery Address / Note'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 10),
          TextField(controller: _pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('লেনদেনের PIN', 'Transaction PIN'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 18),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              icon: const Icon(Icons.shopping_cart_checkout_rounded),
              label: _loading ? const CircularProgressIndicator(color: Colors.white) : Text('${widget.state.t("ক্রয় করুন", "Buy Now")} • ${widget.state.formatBdt(finalCost)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              onPressed: _loading ? null : _order,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pRow(String k, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: TextStyle(fontSize: bold ? 14 : 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)), Text(v, style: TextStyle(fontSize: bold ? 16.5 : 13.5, fontWeight: FontWeight.w900, color: color))]),
      );
}
