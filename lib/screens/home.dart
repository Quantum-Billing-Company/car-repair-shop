import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../device.dart';
import '../main.dart' show serverError;
import '../models.dart';
import '../server/shop_server.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'clients.dart';
import 'expenses.dart';
import 'invoices.dart';
import 'job_form.dart';
import 'jobs.dart';
import 'parties.dart';
import 'products.dart';
import 'purchases.dart';
import 'reports.dart';
import 'sell.dart';
import 'settings.dart';
import 'staff.dart';
import 'vehicles.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  BoardCounts? _b;
  String? _error = serverError;

  @override
  void initState() {
    super.initState();
    Db.jobsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.jobsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = await Db.board();
      if (mounted) setState(() => _b = b);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    // Settings may have changed the tiles; the counts may have changed.
    if (mounted) setState(() {});
    _load();
  }

  Widget _stat(IconData icon, Color color, String label, String value, Widget screen) => Expanded(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(screen),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Column(children: [
                Icon(icon, color: color),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
                ),
                Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11)),
              ]),
            ),
          ),
        ),
      );

  Widget _link() {
    if (Device.isClient) {
      return _chip(Icons.cloud_done_rounded, tr('connected_to').replaceAll('{url}', Device.serverUrl));
    }
    if (ShopServer.running) return _chip(Icons.router_rounded, '${tr('server')}: ${tr('server_running')}');
    return const SizedBox.shrink();
  }

  Widget _chip(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12), overflow: TextOverflow.ellipsis)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Each module gets its own colour so the grid is easy to scan.
    final tiles = <(IconData, Color, String, Widget)>[
      (Icons.car_repair_rounded, const Color(0xFFC62828), 'new_job', const JobForm()),
      (Icons.view_kanban_rounded, const Color(0xFF00897B), 'jobs', const JobsScreen()),
      (Icons.directions_car_filled_rounded, const Color(0xFF1E88E5), 'vehicles', const VehiclesScreen()),
      (Icons.event_note_rounded, const Color(0xFFEF6C00), 'schedule', const AppointmentsScreen()),
      (Icons.groups_rounded, const Color(0xFF5E35B1), 'clients', const ClientsScreen()),
      (Icons.build_circle_rounded, const Color(0xFF6D4C41), 'products', const ProductsScreen()),
      (Icons.point_of_sale_rounded, const Color(0xFF00ACC1), 'counter_sale', const SellScreen()),
      (Icons.receipt_long_rounded, const Color(0xFF3949AB), 'invoices', const InvoicesScreen()),
      (Icons.engineering_rounded, const Color(0xFF546E7A), 'staff', const StaffScreen()),
      (Icons.local_shipping_rounded, const Color(0xFF8D6E63), 'suppliers', const PartiesScreen(kind: 'S')),
      (Icons.shopping_cart_checkout_rounded, const Color(0xFF7CB342), 'purchases', const PurchasesScreen()),
      (Icons.account_balance_wallet_rounded, const Color(0xFFD81B60), 'expenses', const ExpensesScreen()),
      (Icons.insights_rounded, const Color(0xFF1B5E20), 'reports', const ReportsScreen()),
      (Icons.tune_rounded, const Color(0xFF455A64), 'settings', const SettingsScreen()),
    ];
    final b = _b;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(const JobForm()),
        icon: const Icon(Icons.car_repair_rounded),
        label: Text(tr('new_job')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            // Gradient header with bubbles, the shop's name and the date.
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
              child: Container(
                decoration: const BoxDecoration(gradient: blueGradient),
                child: CustomPaint(
                  painter: const Bubbles(),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 18, 16, 22),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.car_repair_rounded, color: Color(0xFFC62828), size: 30),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(app.storeName.isEmpty ? tr('app') : app.storeName,
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: app.lang == 'ar' ? 24 : 20,
                                    fontFamily: app.lang == 'ar' ? 'Lalezar' : null,
                                    fontWeight: app.lang == 'ar' ? FontWeight.normal : FontWeight.bold)),
                            Text(app.date(DateTime.now()), style: const TextStyle(color: Colors.white70)),
                          ]),
                        ),
                        IconButton.filledTonal(
                          tooltip: tr('find_job'),
                          style: IconButton.styleFrom(backgroundColor: Colors.white24, foregroundColor: Colors.white),
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed: () async {
                            await findJob(context);
                            _load();
                          },
                        ),
                      ]),
                      _link(),
                    ]),
                  ),
                ),
              ),
            ),
            if (_error != null)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: Text(tr('server_offline')),
                  subtitle: Text(_error!, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _error = null)),
                ),
              ),
            if (b != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                child: Row(children: [
                  _stat(Icons.car_repair_rounded, const Color(0xFF1E88E5), tr('in_workshop'), '${b.inShop - b.ready}',
                      const JobsScreen()),
                  _stat(Icons.thumb_up_alt_rounded, const Color(0xFFF9A825), tr('awaiting_approval'), '${b.approval}',
                      const JobsScreen()),
                  _stat(Icons.done_all_rounded, const Color(0xFF2E7D32), tr('ready_cars'), '${b.ready}',
                      const JobsScreen(tab: 1)),
                  if (b.late > 0)
                    _stat(Icons.alarm_rounded, const Color(0xFFC62828), tr('late_jobs'), '${b.late}', const JobsScreen())
                  else
                    _stat(Icons.event_note_rounded, const Color(0xFFEF6C00), tr('bookings_today'),
                        '${b.bookingsToday}', const AppointmentsScreen()),
                  _stat(Icons.payments_rounded, const Color(0xFF5E35B1), tr('today_revenue'), app.money(b.revenueToday),
                      const InvoicesScreen()),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.count(
                crossAxisCount: width > 900 ? 6 : (width > 600 ? 4 : 3),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final t in tiles)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _open(t.$4),
                        // The icon grows with the tile, so wide Windows screens
                        // don't show a small icon in a big empty card.
                        child: LayoutBuilder(builder: (context, c) {
                          final side = c.biggest.shortestSide;
                          final icon = (side * 0.42).clamp(50.0, 92.0);
                          final font = (side * 0.085).clamp(13.0, 18.0);
                          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconBadge(t.$1, t.$2, size: icon),
                            SizedBox(height: icon * 0.16),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(tr(t.$3),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: font)),
                            ),
                          ]);
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
