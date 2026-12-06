import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';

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
    try {
      _operators = await widget.api.getOperators();
    } catch (_) {}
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
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: 0.92, crossAxisSpacing: 12, mainAxisSpacing: 12),
                    itemCount: _operators.length,
                    itemBuilder: (_, i) {
                      final op = _operators[i];
                      final color = parseHexColor(op['brand_color']?.toString(), AppColors.primaryBlue);
                      final logoUrl = op['logo_url']?.toString() ?? '';
                      final count = op['offer_count'] ?? 0;
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferListScreen(api: widget.api, state: widget.state, operatorItem: op, onSuccessRefresh: widget.onSuccessRefresh))),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: color.withAlpha(65)),
                            boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 10, offset: const Offset(0, 4))],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (logoUrl.isNotEmpty)
                                ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(logoUrl, width: 48, height: 48, fit: BoxFit.contain, errorBuilder: (_, __, ___) => _opBadge(op['name']?.toString() ?? 'OP', color)))
                              else
                                _opBadge(op['name']?.toString() ?? 'OP', color),
                              const SizedBox(height: 8),
                              Text(op['name']?.toString() ?? '', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                              Text('$count offers', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _opBadge(String name, Color c) {
    return CircleAvatar(
      radius: 24,
      backgroundColor: c.withAlpha(28),
      child: Text(name.isNotEmpty ? name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase() : 'O', style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 16)),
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
      if (_sortLowToHigh) {
        list.sort((a, b) => (a['sell_price_minor'] as num).compareTo(b['sell_price_minor'] as num));
      }
      _offers = list;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _openBuySheet(Map<String, dynamic> offer) {
    final phoneCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    bool busy = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(offer['name']?.toString() ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('${widget.state.t("মূল্য", "Price")}: ${widget.state.formatBdt(offer['sell_price_minor'])}  •  ${widget.state.t("ডিসকাউন্ট", "Discount")}: ${widget.state.formatBdt(offer['discount_minor'])}', style: const TextStyle(color: AppColors.emerald, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: widget.state.t('গ্রাহকের মোবাইল নম্বর', 'Customer Mobile Number'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
              const SizedBox(height: 12),
              TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('আপনার PIN কোড', 'Your PIN Code'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: busy
                      ? null
                      : () async {
                          setS(() => busy = true);
                          try {
                            await widget.api.buyOffer(offerId: offer['id'].toString(), targetPhone: phoneCtrl.text.trim(), pin: pinCtrl.text.trim());
                            widget.onSuccessRefresh();
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('অফার অর্ডার সফলভাবে পাঠানো হয়েছে!', 'Offer order placed successfully!')), backgroundColor: AppColors.emerald));
                          } catch (e) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                          } finally {
                            if (ctx.mounted) setS(() => busy = false);
                          }
                        },
                  child: busy ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('অর্ডার কনফার্ম করুন', 'Confirm Order'), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final opColor = parseHexColor(widget.operatorItem['brand_color']?.toString(), AppColors.primaryBlue);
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
          child: Row(
            children: [
              Text(widget.operatorItem['name']?.toString() ?? '', style: TextStyle(color: opColor, fontWeight: FontWeight.w900, fontSize: 13)),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _searchCtrl, style: const TextStyle(color: Colors.black87, fontSize: 14), decoration: const InputDecoration(hintText: 'Search offer...', border: InputBorder.none, isDense: true), onSubmitted: (_) => _load())),
              InkWell(onTap: _load, child: const Icon(Icons.search, color: AppColors.primaryBlue, size: 20)),
            ],
          ),
        ),
        actions: [
          IconButton(tooltip: 'Sort by price', icon: Icon(_sortLowToHigh ? Icons.sort_rounded : Icons.filter_list_rounded), onPressed: () { setState(() => _sortLowToHigh = !_sortLowToHigh); _load(); }),
        ],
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
                  child: Container(
                    alignment: Alignment.center,
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: active ? Colors.white : Colors.white.withAlpha(32), borderRadius: BorderRadius.circular(20)),
                    child: Text(tab, style: TextStyle(color: active ? AppColors.primaryBlue : Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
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
                      final f = _offers[i];
                      final id = f['id'].toString();
                      final isExp = _expanded.contains(id);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.withAlpha(45)),
                          boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 10, offset: const Offset(0, 4))],
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if ((f['discount_minor'] ?? 0) > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF5C6BC0), AppColors.primaryBlue]), borderRadius: BorderRadius.only(topRight: Radius.circular(15), bottomLeft: Radius.circular(14))),
                                    child: Text('discount: ${widget.state.formatBdt(f['discount_minor'])}', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(radius: 22, backgroundColor: opColor.withAlpha(24), child: Text((widget.operatorItem['name']?.toString() ?? 'O').substring(0, 1).toUpperCase(), style: TextStyle(color: opColor, fontWeight: FontWeight.w900))),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(f['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                        const SizedBox(height: 4),
                                        Text('price: ${widget.state.formatBdt(f['price_minor'])}', style: const TextStyle(color: Colors.deepOrange, fontSize: 13, fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: const Color(0xFF5C6BC0).withAlpha(30), borderRadius: BorderRadius.circular(10)), child: Text(f['offer_type']?.toString() ?? '', style: const TextStyle(color: Color(0xFF3949AB), fontSize: 11.5, fontWeight: FontWeight.w700))),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(color: Colors.grey.withAlpha(28), borderRadius: BorderRadius.circular(10)),
                                              child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.schedule, size: 13, color: AppColors.primaryBlue), const SizedBox(width: 4), Text('${f['validity_days'] ?? 30} days', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600))]),
                                            ),
                                            if ((f['coin_reward'] ?? 0) > 0)
                                              Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.monetization_on_rounded, size: 16, color: Colors.amber), const SizedBox(width: 3), Text('${f['coin_reward']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))]),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                                        onPressed: () => _openBuySheet(f),
                                        child: Text('buy ${widget.state.formatBdt(f['sell_price_minor'])}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                      ),
                                      InkWell(
                                        onTap: () => setState(() => isExp ? _expanded.remove(id) : _expanded.add(id)),
                                        child: Padding(padding: const EdgeInsets.all(4), child: Icon(isExp ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: AppColors.primaryBlue)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (isExp)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                                decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(12), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16))),
                                child: Text((f['description']?.toString().isNotEmpty == true) ? f['description'].toString() : widget.state.t('সব নম্বরে প্রযোজ্য। অর্ডার করার পর দ্রুত অ্যাক্টিভ হবে।', 'Applicable on eligible numbers. Activated shortly after order.'), style: const TextStyle(fontSize: 12.5)),
                              ),
                          ],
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
    try {
      _products = await widget.api.getShopProducts();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _products.where((p) => (p['name']?.toString() ?? '').toLowerCase().contains(_search.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('মাই শপ (My Shop)', 'My Shop')), backgroundColor: AppColors.deepNavy, foregroundColor: Colors.white),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(onChanged: (v) => setState(() => _search = v), decoration: InputDecoration(hintText: widget.state.t('প্রোডাক্ট খুঁজুন...', 'Search products...'), prefixIcon: const Icon(Icons.search_rounded), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.storefront_outlined, size: 64, color: Colors.grey.shade400), const SizedBox(height: 10), Text(widget.state.t('এখনো কোনো প্রোডাক্ট অ্যাড করা হয়নি', 'No products listed yet'), style: TextStyle(color: Colors.grey.shade600))]))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.72, crossAxisSpacing: 12, mainAxisSpacing: 12),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final p = filtered[i];
                            final img = p['image_url']?.toString() ?? '';
                            return InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(api: widget.api, state: widget.state, product: p, onSuccessRefresh: widget.onSuccessRefresh))),
                              child: Container(
                                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.grey.withAlpha(40)), boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 10, offset: const Offset(0, 4))]),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(18)), child: img.isNotEmpty ? Image.network(img, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _placeholder()) : _placeholder())),
                                    Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p['name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                          const SizedBox(height: 6),
                                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(widget.state.formatBdt(p['price_minor']), style: const TextStyle(color: AppColors.emerald, fontWeight: FontWeight.w900, fontSize: 15)), Text('Stock: ${p['stock']}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600))]),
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

  Widget _placeholder() => Container(color: AppColors.primaryBlue.withAlpha(20), child: const Center(child: Icon(Icons.shopping_bag_rounded, size: 44, color: AppColors.primaryBlue)));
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
    setState(() => _loading = true);
    try {
      await widget.api.buyShopProduct(productId: widget.product['id'].toString(), quantity: _qty, deliveryPhone: _phoneCtrl.text.trim(), deliveryAddress: _addrCtrl.text.trim(), pin: _pinCtrl.text.trim());
      widget.onSuccessRefresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('অর্ডার সফল হয়েছে! My Shop History-তে দেখুন।', 'Order placed! Check My Shop History.')), backgroundColor: AppColors.emerald));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final img = p['image_url']?.toString() ?? '';
    final unitMinor = (p['price_minor'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(p['name']?.toString() ?? 'Product'), backgroundColor: AppColors.deepNavy, foregroundColor: Colors.white),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 220, child: img.isNotEmpty ? Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade200, child: const Icon(Icons.shopping_bag, size: 64))) : Container(color: AppColors.primaryBlue.withAlpha(20), child: const Icon(Icons.shopping_bag_rounded, size: 64, color: AppColors.primaryBlue)))),
          const SizedBox(height: 16),
          Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(widget.state.formatBdt(unitMinor), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.emerald)),
          const SizedBox(height: 10),
          Text(p['description']?.toString() ?? '', style: const TextStyle(fontSize: 14.5, height: 1.5)),
          const Divider(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(widget.state.t('পরিমাণ (Quantity)', 'Quantity'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Row(children: [IconButton.outlined(icon: const Icon(Icons.remove), onPressed: _qty > 1 ? () => setState(() => _qty--) : null), Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))), IconButton.outlined(icon: const Icon(Icons.add), onPressed: () => setState(() => _qty++))]),
            ],
          ),
          const SizedBox(height: 12),
          TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: widget.state.t('যোগাযোগের নম্বর', 'Delivery Phone'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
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
              label: _loading ? const CircularProgressIndicator(color: Colors.white) : Text('${widget.state.t("ক্রয় করুন", "Buy Now")} • ${widget.state.formatBdt(unitMinor * _qty)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              onPressed: _loading ? null : _order,
            ),
          ),
        ],
      ),
    );
  }
}
