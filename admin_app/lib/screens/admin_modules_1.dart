import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import '../widgets/admin_brand_badges.dart';

class ServiceControlScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const ServiceControlScreen({super.key, required this.api, required this.state});

  @override
  State<ServiceControlScreen> createState() => _ServiceControlScreenState();
}

class _ServiceControlScreenState extends State<ServiceControlScreen> {
  List<dynamic> _services = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _services = await widget.api.getServices(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _editService(Map<String, dynamic> s) {
    final titleCtrl = TextEditingController(text: s['title']?.toString() ?? '');
    bool active = s['is_active'] == true;
    final cfg = Map<String, dynamic>.from(s['config_json'] is Map ? s['config_json'] : {});
    final isMbanking = s['code'] == 'mbanking';
    Map<String, dynamic> channels = isMbanking && cfg['channels'] is Map
        ? Map<String, dynamic>.from(cfg['channels'])
        : {'bKash': {'active': true, 'commissionPct': 0, 'chargePct': 0}, 'Nagad': {'active': true, 'commissionPct': 0, 'chargePct': 0}};
    bool bkashActive = channels['bKash']?['active'] != false;
    bool nagadActive = channels['Nagad']?['active'] != false;
    final bkashChg = TextEditingController(text: '${channels['bKash']?['chargePct'] ?? 0}');
    final nagadChg = TextEditingController(text: '${channels['Nagad']?['chargePct'] ?? 0}');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Edit: ${s['code']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Service Title', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Active'), value: active, onChanged: (v) => setS(() => active = v)),
                if (isMbanking) ...[
                  const Divider(),
                  const Text('Sub-Channels (bKash & Nagad)', style: TextStyle(fontWeight: FontWeight.w700)),
                  SwitchListTile(title: const Text('bKash Active'), value: bkashActive, onChanged: (v) => setS(() => bkashActive = v)),
                  TextField(controller: bkashChg, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'bKash Charge %', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  SwitchListTile(title: const Text('Nagad Active'), value: nagadActive, onChanged: (v) => setS(() => nagadActive = v)),
                  TextField(controller: nagadChg, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nagad Charge %', border: OutlineInputBorder())),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (isMbanking) {
                  cfg['channels'] = {
                    'bKash': {'active': bkashActive, 'commissionPct': 0, 'chargePct': double.tryParse(bkashChg.text) ?? 0},
                    'Nagad': {'active': nagadActive, 'commissionPct': 0, 'chargePct': double.tryParse(nagadChg.text) ?? 0},
                  };
                }
                await widget.api.updateService(s['code'].toString(), {'title': titleCtrl.text.trim(), 'isActive': active, 'config': cfg});
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('সার্ভিস কন্ট্রোল', 'Service Control')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: _services.length,
                itemBuilder: (_, i) {
                  final s = Map<String, dynamic>.from(_services[i]);
                  final active = s['is_active'] == true;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: (active ? AdminColors.emerald : Colors.orange).withAlpha(32), child: Icon(active ? Icons.check_circle_rounded : Icons.pause_circle_rounded, color: active ? AdminColors.emerald : Colors.orange)),
                      title: Text(s['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('Code: ${s['code']} • ${active ? "Active" : "Deactive"}'),
                      trailing: ElevatedButton(onPressed: () => _editService(s), child: const Text('Edit')),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class OfferManagerScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const OfferManagerScreen({super.key, required this.api, required this.state});

  @override
  State<OfferManagerScreen> createState() => _OfferManagerScreenState();
}

class _OfferManagerScreenState extends State<OfferManagerScreen> {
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

  void _operatorDialog({Map<String, dynamic>? existing}) {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final logoCtrl = TextEditingController(text: existing?['logo_url']?.toString() ?? '');
    final colorCtrl = TextEditingController(text: existing?['brand_color']?.toString() ?? '#1565C0');
    bool active = existing == null ? true : existing['is_active'] == true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'নতুন অপারেটর যোগ করুন' : 'অপারেটর এডিট করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Operator Name (e.g. Robi)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                if (logoCtrl.text.trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: 54, width: 54, child: buildAdminDynamicImage(logoCtrl.text, fit: BoxFit.contain)))),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.photo_library_rounded, size: 17), label: const Text('গ্যালারি থেকে লোগো'), onPressed: () async { final dataUri = await pickImageAsDataUri(ImageSource.gallery); if (dataUri != null) setS(() => logoCtrl.text = dataUri); })),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: logoCtrl, decoration: const InputDecoration(labelText: 'অথবা Logo URL', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: colorCtrl, decoration: const InputDecoration(labelText: 'Brand Hex Color (e.g. #E31837)', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Active'), value: active, onChanged: (v) => setS(() => active = v)),
              ],
            ),
          ),
          actions: [
            if (existing != null) TextButton(onPressed: () async { await widget.api.deleteOperator(existing['id'].toString()); if (ctx.mounted) Navigator.pop(ctx); _load(); }, child: const Text('Delete', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final payload = {'name': nameCtrl.text.trim(), 'logoUrl': logoCtrl.text.trim(), 'brandColor': colorCtrl.text.trim(), 'isActive': active};
                if (existing == null) { await widget.api.createOperator(payload); } else { await widget.api.updateOperator(existing['id'].toString(), payload); }
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('অফার ম্যানেজার', 'Offer Manager')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.add), label: const Text('New Operator', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _operatorDialog()),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: GridView.builder(
                padding: const EdgeInsets.all(14),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.15, crossAxisSpacing: 12, mainAxisSpacing: 12),
                itemCount: _operators.length,
                itemBuilder: (_, i) {
                  final op = Map<String, dynamic>.from(_operators[i]);
                  final opName = op['name']?.toString() ?? 'OP';
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OperatorOffersAdminScreen(api: widget.api, state: widget.state, operatorItem: op))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [InkWell(onTap: () => _operatorDialog(existing: op), child: const Icon(Icons.edit_rounded, size: 18, color: AdminColors.gold))]),
                            AdminProviderBadge(provider: opName, orderType: 'OFFER', size: 46),
                            const SizedBox(height: 8),
                            Text(opName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            Text(op['is_active'] == true ? 'Active • Tap for Offers' : 'Deactive', style: TextStyle(fontSize: 11, color: op['is_active'] == true ? AdminColors.emerald : Colors.red)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class OperatorOffersAdminScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final Map<String, dynamic> operatorItem;
  const OperatorOffersAdminScreen({super.key, required this.api, required this.state, required this.operatorItem});

  @override
  State<OperatorOffersAdminScreen> createState() => _OperatorOffersAdminScreenState();
}

class _OperatorOffersAdminScreenState extends State<OperatorOffersAdminScreen> {
  List<dynamic> _offers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _offers = await widget.api.getOffers(operatorId: widget.operatorItem['id'].toString()); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _offerDialog({Map<String, dynamic>? existing}) {
    final validTypes = ['Minutes', 'Internet', 'Bundles', 'Call Rate'];
    String type = validTypes.contains(existing?['offer_type']?.toString()) ? existing!['offer_type'].toString() : 'Internet';
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: existing != null ? (toDoubleSafe(existing['price_minor']) / 100).toStringAsFixed(0) : '');
    final discCtrl = TextEditingController(text: existing != null ? (toDoubleSafe(existing['discount_minor']) / 100).toStringAsFixed(0) : '0');
    final coinCtrl = TextEditingController(text: '${toIntSafe(existing?['coin_reward'])}');
    final daysCtrl = TextEditingController(text: '${toIntSafe(existing?['validity_days'], 30)}');
    final descCtrl = TextEditingController(text: existing?['description']?.toString() ?? '');
    bool isTop = existing?['is_top'] == true;
    bool isActive = existing == null ? true : existing['is_active'] == true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? '${widget.operatorItem['name']} — নতুন অফার' : 'অফার এডিট করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()), items: validTypes.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setS(() => type = v ?? 'Internet')),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Offer Name (e.g. রবি ৫০ জিবি ৩০ দিন)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Regular Price (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Offer Discount (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: coinCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coin Reward (কত কয়েন পাবে)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: daysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Validity Days', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Note / Description', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Top Offer'), value: isTop, onChanged: (v) => setS(() => isTop = v)),
                SwitchListTile(title: const Text('Active'), value: isActive, onChanged: (v) => setS(() => isActive = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final price = ((double.tryParse(priceCtrl.text.trim()) ?? 0) * 100).round();
                final disc = ((double.tryParse(discCtrl.text.trim()) ?? 0) * 100).round();
                final payload = {'operatorId': widget.operatorItem['id'], 'offerType': type, 'name': nameCtrl.text.trim(), 'priceMinor': price, 'discountMinor': disc, 'coinReward': int.tryParse(coinCtrl.text.trim()) ?? 0, 'validityDays': int.tryParse(daysCtrl.text.trim()) ?? 30, 'description': descCtrl.text.trim(), 'isTop': isTop, 'isActive': isActive};
                try {
                  if (existing == null) { await widget.api.createOffer(payload); } else { await widget.api.updateOffer(existing['id'].toString(), payload); }
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                }
              },
              child: Text(existing == null ? 'Publish Offer' : 'Update Offer'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.operatorItem['name']} Offers'), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.add), label: const Text('Add Offer', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _offerDialog()),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _offers.isEmpty
              ? const Center(child: Text('এখনো কোনো অফার যুক্ত করা হয়নি'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _offers.length,
                    itemBuilder: (_, i) {
                      final f = Map<String, dynamic>.from(_offers[i]);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(f['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${f['offer_type']} • Reg: ${widget.state.bdt(f['price_minor'])} • Disc: ${widget.state.bdt(f['discount_minor'])} • Sell: ${widget.state.bdt(f['sell_price_minor'])} • Coin: ${toIntSafe(f['coin_reward'])}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(icon: const Icon(Icons.edit_rounded, color: AdminColors.gold), onPressed: () => _offerDialog(existing: f)),
                              Switch(value: f['is_active'] == true, onChanged: (v) async { await widget.api.updateOffer(f['id'].toString(), {'isActive': v}); _load(); }),
                              IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteOffer(f['id'].toString()); _load(); }),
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

// 3. My Shop Manager (Regular Price + DISCOUNT + Coin Reward + Gallery/Camera Photo Upload!)
class ShopManagerScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const ShopManagerScreen({super.key, required this.api, required this.state});

  @override
  State<ShopManagerScreen> createState() => _ShopManagerScreenState();
}

class _ShopManagerScreenState extends State<ShopManagerScreen> {
  List<dynamic> _products = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _products = await widget.api.getProducts(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _productDialog({Map<String, dynamic>? item}) {
    final nameCtrl = TextEditingController(text: item?['name']?.toString() ?? '');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: item != null ? (toDoubleSafe(item['price_minor']) / 100).toStringAsFixed(0) : '');
    final discCtrl = TextEditingController(text: item != null ? (toDoubleSafe(item['discount_minor']) / 100).toStringAsFixed(0) : '0');
    final imgCtrl = TextEditingController(text: item?['image_url']?.toString() ?? '');
    final stockCtrl = TextEditingController(text: '${toIntSafe(item?['stock'], 10)}');
    final coinCtrl = TextEditingController(text: '${toIntSafe(item?['coin_reward'])}');
    bool active = item == null ? true : item['is_active'] == true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(item == null ? 'নতুন প্রোডাক্ট যোগ করুন' : 'প্রোডাক্ট এডিট করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (imgCtrl.text.trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(height: 110, width: double.infinity, child: buildAdminDynamicImage(imgCtrl.text, fit: BoxFit.cover)))),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.photo_library_rounded, size: 17), label: const Text('গ্যালারি'), onPressed: () async { final u = await pickImageAsDataUri(ImageSource.gallery); if (u != null) setS(() => imgCtrl.text = u); })),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.camera_alt_rounded, size: 17), label: const Text('ক্যামেরা'), onPressed: () async { final u = await pickImageAsDataUri(ImageSource.camera); if (u != null) setS(() => imgCtrl.text = u); })),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Product Name', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Regular Price (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Product Discount (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stock Quantity', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: coinCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coin Reward (কত কয়েন পাবে)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: imgCtrl, decoration: const InputDecoration(labelText: 'অথবা Image URL', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Details / Description', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Active'), value: active, onChanged: (v) => setS(() => active = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final data = {
                  'name': nameCtrl.text.trim(),
                  'description': descCtrl.text.trim(),
                  'priceMinor': ((double.tryParse(priceCtrl.text.trim()) ?? 0) * 100).round(),
                  'discountMinor': ((double.tryParse(discCtrl.text.trim()) ?? 0) * 100).round(),
                  'imageUrl': imgCtrl.text.trim(),
                  'stock': int.tryParse(stockCtrl.text.trim()) ?? 10,
                  'coinReward': int.tryParse(coinCtrl.text.trim()) ?? 0,
                  'isActive': active,
                };
                try {
                  if (item == null) { await widget.api.createProduct(data); } else { await widget.api.updateProduct(item['id'].toString(), data); }
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                }
              },
              child: Text(item == null ? 'Save Product' : 'Update Product'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('মাই শপ ম্যানেজার', 'My Shop Manager')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.add_shopping_cart), label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _productDialog()),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _products.isEmpty
              ? const Center(child: Text('My Shop-এ এখনো কোনো প্রোডাক্ট নেই'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _products.length,
                    itemBuilder: (_, i) {
                      final p = Map<String, dynamic>.from(_products[i]);
                      final img = p['image_url']?.toString() ?? '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 46, height: 46, child: img.isNotEmpty ? buildAdminDynamicImage(img, fit: BoxFit.cover) : const AdminProviderBadge(provider: 'My Shop', orderType: 'SHOP', size: 46))),
                          title: Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('Reg: ${widget.state.bdt(p['price_minor'])} • Disc: ${widget.state.bdt(p['discount_minor'])} • Sell: ${widget.state.bdt(p['sell_price_minor'] ?? p['price_minor'])}\nStock: ${toIntSafe(p['stock'])} • Coin: ${toIntSafe(p['coin_reward'])}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(icon: const Icon(Icons.edit_rounded, color: AdminColors.gold), onPressed: () => _productDialog(item: p)),
                              IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteProduct(p['id'].toString()); _load(); }),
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

// 4. Orders & History (v6: Unified Pending Queue + Direct Add Balance Approve/Reject + Search + MEMBERSHIP Filter + BST Time + Public reload()!)
class OrdersManagerScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final String initialStatus;
  final bool embedded;
  final VoidCallback? onDataChanged;
  const OrdersManagerScreen({
    super.key,
    required this.api,
    required this.state,
    this.initialStatus = 'PENDING',
    this.embedded = false,
    this.onDataChanged,
  });

  @override
  State<OrdersManagerScreen> createState() => OrdersManagerScreenState();
}

class OrdersManagerScreenState extends State<OrdersManagerScreen> {
  String _status = 'PENDING';
  String _type = 'ALL';
  String _search = '';
  DateTimeRange? _dateRange;
  List<dynamic> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
  }

  Future<void> reload() => _load();

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDateRange() async {
    final res = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _dateRange);
    if (res != null) { setState(() => _dateRange = res); _load(); }
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      _orders = await widget.api.getOrders(
        status: _status,
        type: _type,
        from: _dateRange != null ? _fmtDate(_dateRange!.start) : null,
        to: _dateRange != null ? _fmtDate(_dateRange!.end) : null,
      );
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _copyChip(String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label কপি হয়েছে: $text'), duration: const Duration(seconds: 1), backgroundColor: AdminColors.emerald));
  }

  void _approveAddBalanceDialog(Map<String, dynamic> req) {
    final pinCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Verified');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add Balance Approve (${widget.state.bdt(req['amount_minor'])})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('User: ${req['user_name']} (${req['user_phone']})\n${req['provider']} • ${req['trnx_note'] ?? ''}'),
            const SizedBox(height: 12),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Admin Note', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'অ্যাডমিন PIN দিন *', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
            onPressed: () async {
              try {
                await widget.api.approveAddBalance(req['id'].toString(), noteCtrl.text.trim(), pinCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
                widget.onDataChanged?.call();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ব্যালেন্স অ্যাপ্রুভ ও যুক্ত হয়েছে ✅'), backgroundColor: AdminColors.emerald));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Approve & Credit'),
          ),
        ],
      ),
    );
  }

  void _rejectAddBalanceDialog(Map<String, dynamic> req) {
    final reasonCtrl = TextEditingController(text: 'Invalid TrxID');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Balance বাতিল করুন?'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'বাতিলের কারণ', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () async {
              try {
                await widget.api.cancelAddBalance(req['id'].toString(), reasonCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
                widget.onDataChanged?.call();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  void _actionDialog(Map<String, dynamic> order, String mode) {
    final isApprove = mode == 'APPROVE';
    final isProcessing = mode == 'PROCESSING';
    final ctrl = TextEditingController(
      text: isApprove ? 'last: (0000)' : isProcessing ? 'অর্ডারটি প্রসেসিং চলছে...' : 'ai numbere offer ta pabe na',
    );
    String receiptDataUri = order['receipt_image']?.toString() ?? '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(
            isApprove
                ? (order['status'] == 'CANCEL' ? 'Cancel থেকে Success করুন' : 'অর্ডার Approve করুন')
                : isProcessing
                    ? 'Processing হিসেবে মার্ক করুন'
                    : (order['status'] == 'COMPLETE' ? 'Complete থেকে Cancel ও রিফান্ড করুন' : 'অর্ডার Cancel ও রিফান্ড করুন'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: ctrl, decoration: InputDecoration(labelText: isApprove ? 'Trnx ID / Last Number Note' : isProcessing ? 'Processing Note' : 'বাতিলের কারণ', border: const OutlineInputBorder())),
                if (isApprove) ...[
                  const SizedBox(height: 12),
                  const Text('রিসিট ছবি যুক্ত করুন (ঐচ্ছিক)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.camera_alt_rounded, size: 18), label: const Text('ক্যামেরা'), onPressed: () async { final img = await pickImageAsDataUri(ImageSource.camera); if (img != null) setS(() => receiptDataUri = img); })),
                      const SizedBox(width: 8),
                      Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.photo_library_rounded, size: 18), label: const Text('গ্যালারি'), onPressed: () async { final img = await pickImageAsDataUri(ImageSource.gallery); if (img != null) setS(() => receiptDataUri = img); })),
                    ],
                  ),
                  if (receiptDataUri.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Stack(
                      children: [
                        ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: 120, width: double.infinity, child: buildAdminDynamicImage(receiptDataUri, fit: BoxFit.cover))),
                        Positioned(top: 4, right: 4, child: IconButton.filled(style: IconButton.styleFrom(backgroundColor: Colors.redAccent), icon: const Icon(Icons.close, size: 16, color: Colors.white), onPressed: () => setS(() => receiptDataUri = ''))),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: isApprove ? AdminColors.emerald : isProcessing ? Colors.blueAccent : Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  if (isApprove) {
                    await widget.api.approveOrder(order['id'].toString(), ctrl.text.trim(), receiptImage: receiptDataUri);
                  } else if (isProcessing) {
                    await widget.api.markProcessing(order['id'].toString(), ctrl.text.trim());
                  } else {
                    await widget.api.cancelOrder(order['id'].toString(), ctrl.text.trim());
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _load();
                  widget.onDataChanged?.call();
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                }
              },
              child: Text(isApprove ? 'Approve & Send' : isProcessing ? 'Set Processing' : 'Cancel & Refund'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _orders
        : _orders.where((raw) {
            final o = Map<String, dynamic>.from(raw);
            final ordNo = '#ab-${toIntSafe(o['order_no'])}';
            return (o['target_phone']?.toString().toLowerCase().contains(q) ?? false) ||
                (o['user_phone']?.toString().toLowerCase().contains(q) ?? false) ||
                (o['user_name']?.toString().toLowerCase().contains(q) ?? false) ||
                (o['provider']?.toString().toLowerCase().contains(q) ?? false) ||
                (o['trnx_note']?.toString().toLowerCase().contains(q) ?? false) ||
                (o['order_type']?.toString().toLowerCase().contains(q) ?? false) ||
                ordNo.contains(q);
          }).toList();

    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: widget.state.t('নম্বর, #AB-ID, নাম বা TrxID খুঁজুন...', 'Search phone, #AB-ID, user, TrxID...'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(tooltip: 'Date Filter', icon: Icon(Icons.date_range_rounded, color: _dateRange != null ? AdminColors.gold : null), onPressed: _pickDateRange),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['PENDING', 'PROCESSING', 'COMPLETE', 'CANCEL', 'ALL'].map((st) {
              return Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(selected: _status == st, label: Text(st, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)), onSelected: (_) { setState(() => _status = st); _load(); }));
            }).toList(),
          ),
        ),
        if (_dateRange != null)
          Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), color: AdminColors.indigo.withAlpha(35), child: Row(children: [const Icon(Icons.calendar_today, size: 14, color: AdminColors.gold), const SizedBox(width: 8), Expanded(child: Text('${_fmtDate(_dateRange!.start)}  →  ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))), TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear'))])),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['ALL', 'RECHARGE', 'MBANKING', 'OFFER', 'SHOP', 'BALANCE_ADD', 'MEMBERSHIP', 'WITHDRAWAL'].map((tp) {
              return Padding(padding: const EdgeInsets.only(right: 6), child: FilterChip(selected: _type == tp, label: Text(tp == 'BALANCE_ADD' ? 'Balance Add' : tp, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)), onSelected: (_) { setState(() => _type = tp); _load(); }));
            }).toList(),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        children: [
                          SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                          Center(
                            child: Column(
                              children: [
                                Icon(Icons.inbox_rounded, size: 54, color: Colors.grey.shade500),
                                const SizedBox(height: 10),
                                Text(widget.state.t('কোনো অর্ডার বা রিকোয়েস্ট নেই', 'No orders or requests found'), style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final o = Map<String, dynamic>.from(filtered[i]);
                          final st = (o['status']?.toString() ?? 'PENDING').toUpperCase();
                          final orderNo = toIntSafe(o['order_no']);
                          final orderType = (o['order_type']?.toString() ?? '').toUpperCase();
                          final isPending = st == 'PENDING';
                          final isProcessing = st == 'PROCESSING';
                          final isComplete = st == 'COMPLETE';
                          final isCancel = st == 'CANCEL';
                          final isAddBalanceReq = orderType == 'ADD_BALANCE';
                          final isNonEditableType = orderType == 'ADD_BALANCE' || orderType == 'ADMIN_RECEIVE' || orderType == 'MEMBERSHIP';
                          final targetNum = o['target_phone']?.toString() ?? '';
                          final rawAmt = (toDoubleSafe(o['amount_minor']) / 100).toStringAsFixed(0);
                          final discMinor = toIntSafe(o['discount_minor']);
                          final memDiscMinor = toIntSafe(o['member_discount_minor']);
                          final costMinor = toIntSafe(o['cost_minor'], toIntSafe(o['amount_minor']));
                          final coinReward = toIntSafe(o['coin_reward']);
                          final hasReceipt = (o['receipt_image']?.toString().trim() ?? '').isNotEmpty;
                          final timeStr = formatDhakaTime(o['created_at']);
                          final stCol = isComplete ? AdminColors.emerald : isCancel ? Colors.redAccent : isProcessing ? Colors.blueAccent : Colors.orange;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: AdminColors.cardBorder(context, stCol), width: 1.3)),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      AdminProviderBadge(provider: o['provider']?.toString() ?? '', orderType: orderType, size: 44),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${orderNo > 0 ? "#AB-$orderNo • " : ""}${o['provider']} ($orderType)', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                                            Text('User: ${o['user_name']} (${o['user_phone']})', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                                          ],
                                        ),
                                      ),
                                      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: stCol, borderRadius: BorderRadius.circular(8)), child: Text(st, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800))),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (targetNum.isNotEmpty)
                                        InkWell(
                                          onTap: () => _copyChip('নম্বর', targetNum),
                                          borderRadius: BorderRadius.circular(10),
                                          child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AdminColors.brightBlue.withAlpha(42), borderRadius: BorderRadius.circular(10), border: Border.all(color: AdminColors.cyan)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.copy_rounded, size: 15, color: AdminColors.gold), const SizedBox(width: 6), Text(targetNum, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5))])),
                                        ),
                                      InkWell(
                                        onTap: () => _copyChip('টাকার পরিমাণ', rawAmt),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: AdminColors.emerald.withAlpha(40), borderRadius: BorderRadius.circular(10), border: Border.all(color: AdminColors.emerald)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.copy_rounded, size: 15, color: AdminColors.emerald), const SizedBox(width: 6), Text('৳$rawAmt', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AdminColors.gold))])),
                                      ),
                                    ],
                                  ),
                                  if (discMinor > 0 || memDiscMinor > 0 || coinReward > 0) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(color: AdminColors.indigo.withAlpha(28), borderRadius: BorderRadius.circular(10)),
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Text('Regular: ৳$rawAmt', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                          if (discMinor > 0) Text('Offer/Shop Disc: -${widget.state.bdt(discMinor)}', style: const TextStyle(fontSize: 12, color: Colors.orangeAccent, fontWeight: FontWeight.w700)),
                                          if (memDiscMinor > 0) Text('Member Disc: -${widget.state.bdt(memDiscMinor)}', style: const TextStyle(fontSize: 12, color: AdminColors.emerald, fontWeight: FontWeight.w700)),
                                          Text('User Paid: ${widget.state.bdt(costMinor)}', style: const TextStyle(fontSize: 12.5, color: AdminColors.gold, fontWeight: FontWeight.w900)),
                                          if (coinReward > 0) Text('Coin: +$coinReward', style: const TextStyle(fontSize: 12, color: Colors.amberAccent, fontWeight: FontWeight.w700)),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(child: Text('${o['trnx_note'] ?? ''}\n$timeStr (BD Time)', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade400))),
                                      if (hasReceipt) const Icon(Icons.photo_library_rounded, size: 17, color: AdminColors.emerald),
                                    ],
                                  ),
                                  // DIRECT ADD BALANCE APPROVE / REJECT RIGHT IN PENDING TAB!
                                  if (isAddBalanceReq && isPending) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.verified_rounded, size: 16), onPressed: () => _approveAddBalanceDialog(o), label: const Text('Approve (PIN)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)))),
                                        const SizedBox(width: 8),
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.cancel_outlined, size: 16), onPressed: () => _rejectAddBalanceDialog(o), label: const Text('Reject', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)))),
                                      ],
                                    ),
                                  ],
                                  if (!isNonEditableType && (isPending || isProcessing)) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.check_circle_outline, size: 16), onPressed: () => _actionDialog(o, 'APPROVE'), label: const Text('Approve', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))),
                                        if (isPending) ...[
                                          const SizedBox(width: 6),
                                          Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.hourglass_top_rounded, size: 15), onPressed: () => _actionDialog(o, 'PROCESSING'), label: const Text('Process', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))),
                                        ],
                                        const SizedBox(width: 6),
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.cancel_outlined, size: 16), onPressed: () => _actionDialog(o, 'CANCEL'), label: const Text('Cancel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))),
                                      ],
                                    ),
                                  ],
                                  if (!isNonEditableType && isCancel) ...[
                                    const SizedBox(height: 8),
                                    SizedBox(width: double.infinity, child: OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: AdminColors.emerald, side: const BorderSide(color: AdminColors.emerald), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.check_circle_rounded, size: 17), label: const Text('Edit → Success (Complete করুন)', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _actionDialog(o, 'APPROVE'))),
                                  ],
                                  if (!isNonEditableType && isComplete) ...[
                                    const SizedBox(height: 8),
                                    SizedBox(width: double.infinity, child: OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent, side: const BorderSide(color: Colors.redAccent), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), icon: const Icon(Icons.undo_rounded, size: 17), label: const Text('Edit → Cancel ও টাকা ফেরত দিন', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _actionDialog(o, 'CANCEL'))),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(appBar: AppBar(title: Text(widget.state.t('অর্ডার ও হিস্টরি', 'Orders & History')), flexibleSpace: Container(decoration: const BoxDecoration(gradient: AdminColors.headerGradient)), foregroundColor: Colors.white), body: body);
  }
}
