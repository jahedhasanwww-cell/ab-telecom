import 'package:flutter/material.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';

// 1. Service Control (Recharge, bKash/Nagad + sub-channels, Offer, My Shop, Custom Slot)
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
    try {
      _services = await widget.api.getServices();
    } catch (_) {}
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
                  final s = _services[i];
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

// 2. Offer Manager (Operators with editable Name & Logo URL + Offers CRUD)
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
    try {
      _operators = await widget.api.getOperators();
    } catch (_) {}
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
                TextField(controller: logoCtrl, decoration: const InputDecoration(labelText: 'Logo Image URL (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: colorCtrl, decoration: const InputDecoration(labelText: 'Brand Hex Color (e.g. #E31837)', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Active'), value: active, onChanged: (v) => setS(() => active = v)),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await widget.api.deleteOperator(existing['id'].toString());
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                },
                child: const Text('Delete', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final payload = {'name': nameCtrl.text.trim(), 'logoUrl': logoCtrl.text.trim(), 'brandColor': colorCtrl.text.trim(), 'isActive': active};
                if (existing == null) {
                  await widget.api.createOperator(payload);
                } else {
                  await widget.api.updateOperator(existing['id'].toString(), payload);
                }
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AdminColors.gold,
        foregroundColor: AdminColors.navy,
        icon: const Icon(Icons.add),
        label: const Text('New Operator', style: TextStyle(fontWeight: FontWeight.w800)),
        onPressed: () => _operatorDialog(),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: GridView.builder(
                padding: const EdgeInsets.all(14),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.15, crossAxisSpacing: 12, mainAxisSpacing: 12),
                itemCount: _operators.length,
                itemBuilder: (_, i) {
                  final op = _operators[i];
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OperatorOffersAdminScreen(api: widget.api, state: widget.state, operatorItem: op))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                InkWell(onTap: () => _operatorDialog(existing: op), child: const Icon(Icons.edit_rounded, size: 18, color: AdminColors.gold)),
                              ],
                            ),
                            const Icon(Icons.sim_card_rounded, size: 34, color: AdminColors.indigo),
                            const SizedBox(height: 8),
                            Text(op['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
    try {
      _offers = await widget.api.getOffers(operatorId: widget.operatorItem['id'].toString());
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _addOfferDialog() {
    String type = 'Internet';
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final discCtrl = TextEditingController(text: '0');
    final coinCtrl = TextEditingController(text: '0');
    final daysCtrl = TextEditingController(text: '30');
    final descCtrl = TextEditingController();
    final proExtraCtrl = TextEditingController(text: '0');
    bool isTop = false;
    bool isActive = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('${widget.operatorItem['name']} — নতুন অফার'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                  items: ['Minutes', 'Internet', 'Bundles', 'Call Rate'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                  onChanged: (v) => setS(() => type = v ?? 'Internet'),
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Offer Name (e.g. রবি ৫০ জিবি ৩০ দিন)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Regular Price (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount / Commission (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: coinCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coin Reward', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: daysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Validity Days', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: proExtraCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pro Member Extra Discount (৳)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Note / Description', border: OutlineInputBorder())),
                SwitchListTile(title: const Text('Top Offer'), value: isTop, onChanged: (v) => setS(() => isTop = v)),
                SwitchListTile(title: const Text('Active'), value: isActive, onChanged: (v) => setS(() => isActive = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final price = ((double.tryParse(priceCtrl.text) ?? 0) * 100).round();
                final disc = ((double.tryParse(discCtrl.text) ?? 0) * 100).round();
                final proExtra = ((double.tryParse(proExtraCtrl.text) ?? 0) * 100).round();
                await widget.api.createOffer({
                  'operatorId': widget.operatorItem['id'],
                  'offerType': type,
                  'name': nameCtrl.text.trim(),
                  'priceMinor': price,
                  'discountMinor': disc,
                  'coinReward': int.tryParse(coinCtrl.text) ?? 0,
                  'validityDays': int.tryParse(daysCtrl.text) ?? 30,
                  'description': descCtrl.text.trim(),
                  'isTop': isTop,
                  'isActive': isActive,
                  'proExtraMinor': proExtra,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              },
              child: const Text('Publish Offer'),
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
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.add), label: const Text('Add Offer', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _addOfferDialog),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _offers.isEmpty
              ? const Center(child: Text('এখনো কোনো অফার যুক্ত করা হয়নি'))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: _offers.length,
                  itemBuilder: (_, i) {
                    final f = _offers[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(f['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${f['offer_type']} • Price: ${widget.state.bdt(f['price_minor'])} • Sell: ${widget.state.bdt(f['sell_price_minor'])}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(value: f['is_active'] == true, onChanged: (v) async { await widget.api.updateOffer(f['id'].toString(), {'isActive': v}); _load(); }),
                            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteOffer(f['id'].toString()); _load(); }),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

// 3. My Shop Manager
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
    try {
      _products = await widget.api.getProducts();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _productDialog({Map<String, dynamic>? item}) {
    final nameCtrl = TextEditingController(text: item?['name']?.toString() ?? '');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: item != null ? '${((item['price_minor'] as num) / 100).toStringAsFixed(0)}' : '');
    final imgCtrl = TextEditingController(text: item?['image_url']?.toString() ?? '');
    final stockCtrl = TextEditingController(text: '${item?['stock'] ?? 10}');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'নতুন প্রোডাক্ট যোগ করুন' : 'প্রোডাক্ট এডিট করুন'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Product Name', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (৳)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stock Quantity', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: imgCtrl, decoration: const InputDecoration(labelText: 'Photo Image URL', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Details / Description', border: OutlineInputBorder())),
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
                'priceMinor': ((double.tryParse(priceCtrl.text) ?? 0) * 100).round(),
                'imageUrl': imgCtrl.text.trim(),
                'stock': int.tryParse(stockCtrl.text) ?? 10,
              };
              if (item == null) {
                await widget.api.createProduct(data);
              } else {
                await widget.api.updateProduct(item['id'].toString(), data);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Save Product'),
          ),
        ],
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
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: _products.length,
                  itemBuilder: (_, i) {
                    final p = _products[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: AdminColors.indigo, child: Icon(Icons.shopping_bag, color: Colors.white)),
                        title: Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${widget.state.bdt(p['price_minor'])} • Stock: ${p['stock']}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(icon: const Icon(Icons.edit, color: AdminColors.gold), onPressed: () => _productDialog(item: p)),
                            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteProduct(p['id'].toString()); _load(); }),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

// 4. Orders & History (Approve with Trnx Note / Cancel with Auto-Refund)
class OrdersManagerScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final String initialStatus;
  final bool embedded;
  const OrdersManagerScreen({super.key, required this.api, required this.state, this.initialStatus = 'PENDING', this.embedded = false});

  @override
  State<OrdersManagerScreen> createState() => _OrdersManagerScreenState();
}

class _OrdersManagerScreenState extends State<OrdersManagerScreen> {
  String _status = 'PENDING';
  String _type = 'ALL';
  List<dynamic> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _orders = await widget.api.getOrders(status: _status, type: _type);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _actionDialog(Map<String, dynamic> order, bool approve) {
    final ctrl = TextEditingController(text: approve ? 'last: (0000)' : 'ai numbere offer ta pabe na');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? 'অর্ডার Approve করুন' : 'অর্ডার Cancel ও রিফান্ড করুন'),
        content: TextField(controller: ctrl, decoration: InputDecoration(labelText: approve ? 'Trnx Reference Note' : 'বাতিলের কারণ (ইউজার দেখবে)', border: const OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: approve ? AdminColors.emerald : Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () async {
              try {
                if (approve) {
                  await widget.api.approveOrder(order['id'].toString(), ctrl.text.trim());
                } else {
                  await widget.api.cancelOrder(order['id'].toString(), ctrl.text.trim());
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: Text(approve ? 'Approve' : 'Cancel & Refund'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: ['PENDING', 'COMPLETE', 'CANCEL', 'ALL'].map((st) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    selected: _status == st,
                    label: FittedBox(child: Text(st, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                    onSelected: (_) { setState(() => _status = st); _load(); },
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['ALL', 'RECHARGE', 'MBANKING', 'OFFER', 'SHOP', 'WITHDRAWAL'].map((tp) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(selected: _type == tp, label: Text(tp, style: const TextStyle(fontSize: 11.5)), onSelected: (_) { setState(() => _type = tp); _load(); }),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _orders.isEmpty
                  ? Center(child: Text(widget.state.t('কোনো অর্ডার নেই', 'No orders found')))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: _orders.length,
                        itemBuilder: (_, i) {
                          final o = _orders[i];
                          final st = o['status']?.toString() ?? 'PENDING';
                          final isPending = st == 'PENDING';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Chip(label: Text('${o['order_type']} • ${o['provider']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5))),
                                      Text(widget.state.bdt(o['amount_minor']), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AdminColors.gold)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text('Target: ${o['target_phone']}  |  User: ${o['user_name']} (${o['user_phone']})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                  if ((o['trnx_note']?.toString() ?? '').isNotEmpty)
                                    Padding(padding: const EdgeInsets.only(top: 4), child: Text('Note: ${o['trnx_note']}', style: const TextStyle(fontSize: 12.5))),
                                  if (isPending) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), icon: const Icon(Icons.check, size: 18), label: const Text('Approve'), onPressed: () => _actionDialog(o, true))),
                                        const SizedBox(width: 10),
                                        Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white), icon: const Icon(Icons.close, size: 18), label: const Text('Cancel'), onPressed: () => _actionDialog(o, false))),
                                      ],
                                    ),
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
    return Scaffold(appBar: AppBar(title: Text(widget.state.t('অর্ডার ও হিস্টরি', 'Orders & History')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white), body: body);
  }
}
