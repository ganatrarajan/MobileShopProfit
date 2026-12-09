import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_colors.dart';
import '../../cash_register/data/cash_register_repository.dart';
import '../../cash_register/models/cash_register_models.dart';
import '../models/dashboard_data.dart';
import 'widgets/payment_reminders_banner.dart';
import '../../technician/presentation/technician_my_work_screen.dart';
import 'staff_account_screen.dart';

class StaffDashboardScreen extends StatefulWidget {
  final Function(int)? onTabSelected;

  const StaffDashboardScreen({super.key, this.onTabSelected});

  @override
  State<StaffDashboardScreen> createState() => StaffDashboardScreenState();
}

class StaffDashboardScreenState extends State<StaffDashboardScreen> {
  final ApiClient _apiClient = ApiClient();
  final CashRegisterRepository _cashRepo = CashRegisterRepository();

  Map<String, dynamic>? _user;
  Map<String, dynamic>? _shop;
  Map<String, dynamic> _stats = {};
  CashRegisterSummary? _cashSummary;
  String _period = 'today';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final user = await AuthStorage().getUser();
    final shop = await AuthStorage().getShop();
    if (mounted) {
      setState(() {
        _user = user;
        _shop = shop;
      });
    }
    await Future.wait([
      _fetchStats(),
      _fetchCashSummary(),
    ]);
  }

  Future<void> _fetchStats() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final res = await _apiClient.get('${ApiEndpoints.staffDashboard}?period=$_period');
      if (mounted) {
        setState(() {
          if (res.success && res.data is Map) {
            _stats = Map<String, dynamic>.from(res.data);
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchCashSummary() async {
    if (!_hasPerm('cash_register')) return;
    final res = await _cashRepo.getSummary();
    if (mounted && res.success && res.data != null) {
      setState(() => _cashSummary = res.data);
    }
  }

  bool _hasPerm(String module) {
    return AuthStorage.hasModulePermission(_user, module);
  }

  bool get _isTechnician => (_user?['role']?.toString().toLowerCase() ?? '') == 'technician';

  int _tabIndexFor(String module) {
    int idx = 1;
    if (module == 'repairs') return idx;
    if (_hasPerm('repairs')) idx++;
    if (module == 'used_mobiles') return idx;
    if (_hasPerm('used_mobiles')) idx++;
    if (module == 'sales') return idx;
    if (_hasPerm('sales')) idx++;
    if (module == 'purchases') return idx;
    return -1;
  }

  void _openTabOrRoute(String module, String routeName) {
    final tabIdx = _tabIndexFor(module);
    if (tabIdx > 0 && widget.onTabSelected != null) {
      widget.onTabSelected!(tabIdx);
    } else {
      Navigator.pushNamed(context, routeName).then((_) => _loadAll());
    }
  }

  Future<void> _pushRouteAndRefresh(String routeName) async {
    await Navigator.pushNamed(context, routeName);
    _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkBackground : AppColors.background;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final mutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    final staffName = _user?['name']?.toString() ?? 'Staff Member';
    final shopName = _shop?['name']?.toString() ?? 'MyRepairHub';

    return Scaffold(
      backgroundColor: bgColor,
      drawer: _buildStaffDrawer(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shopName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Staff Workspace • $staffName',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadAll,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'All Permitted Menus',
            onSelected: (val) {
              switch (val) {
                case 'repairs':
                  _openTabOrRoute('repairs', AppRoutes.repairs);
                  break;
                case 'sales':
                  _openTabOrRoute('sales', AppRoutes.sales);
                  break;
                case 'used_mobiles':
                  _openTabOrRoute('used_mobiles', AppRoutes.usedMobiles);
                  break;
                case 'purchases':
                  _openTabOrRoute('purchases', AppRoutes.purchases);
                  break;
                case 'inventory':
                  _pushRouteAndRefresh(AppRoutes.inventory);
                  break;
                case 'expenses':
                  _pushRouteAndRefresh(AppRoutes.expenses);
                  break;
                case 'cash_register':
                  _pushRouteAndRefresh(AppRoutes.cashRegister);
                  break;
                case 'customers':
                  _pushRouteAndRefresh(AppRoutes.customers);
                  break;
                case 'my_work':
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const TechnicianMyWorkScreen()));
                  break;
                case 'account':
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffAccountScreen()));
                  break;
              }
            },
            itemBuilder: (ctx) => [
              if (_hasPerm('repairs'))
                const PopupMenuItem(value: 'repairs', child: _MenuRow(Icons.build_circle_rounded, 'Repairs & Job Cards')),
              if (_hasPerm('sales'))
                const PopupMenuItem(value: 'sales', child: _MenuRow(Icons.receipt_long_rounded, 'Sales & Invoicing')),
              if (_hasPerm('used_mobiles'))
                const PopupMenuItem(value: 'used_mobiles', child: _MenuRow(Icons.phone_android_rounded, 'Used Mobiles')),
              if (_hasPerm('purchases')) ...[
                const PopupMenuItem(value: 'purchases', child: _MenuRow(Icons.shopping_bag_rounded, 'Stock & Purchases')),
                const PopupMenuItem(value: 'inventory', child: _MenuRow(Icons.inventory_2_rounded, 'Inventory Stock')),
              ],
              if (_hasPerm('expenses'))
                const PopupMenuItem(value: 'expenses', child: _MenuRow(Icons.money_off_csred_rounded, 'Daily Expenses')),
              if (_hasPerm('cash_register'))
                const PopupMenuItem(value: 'cash_register', child: _MenuRow(Icons.point_of_sale_rounded, 'Cash & Money Register')),
              if (_hasPerm('customers'))
                const PopupMenuItem(value: 'customers', child: _MenuRow(Icons.people_alt_rounded, 'Customers Directory')),
              if (_isTechnician)
                const PopupMenuItem(value: 'my_work', child: _MenuRow(Icons.monetization_on_rounded, 'My Work & Profit')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'account', child: _MenuRow(Icons.person_rounded, 'My Account & Settings')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        color: AppColors.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Period Switcher
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Overview',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor),
                  ),
                  Row(
                    children: [
                      _periodChip('today', 'Today'),
                      const SizedBox(width: 8),
                      _periodChip('this_month', 'This Month'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Payment Due Reminders Alert (1 day prior, due today, overdue)
              if (_stats['payment_reminders'] is List && (_stats['payment_reminders'] as List).isNotEmpty)
                PaymentRemindersBanner(
                  reminders: (_stats['payment_reminders'] as List)
                      .map((e) => PaymentReminderItem.fromJson(Map<String, dynamic>.from(e)))
                      .toList(),
                  onUpdated: _loadAll,
                ),

              // Cash & Money Register Top Card (only if cash_register permission)
              if (_hasPerm('cash_register')) ...[
                _buildCashRegisterCard(isDark),
                const SizedBox(height: 14),
              ],

              // Operational Summary Cards (only for granted permissions)
              if (_isLoading && _stats.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                )
              else
                _buildSummarySection(isDark, textColor, mutedColor),

              const SizedBox(height: 20),

              // Quick Actions Section
              Text(
                'Quick Actions',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor),
              ),
              const SizedBox(height: 4),
              Text(
                'Tap to create or record quickly',
                style: TextStyle(fontSize: 11.5, color: mutedColor),
              ),
              const SizedBox(height: 10),
              _buildQuickActionsGrid(isDark),

              const SizedBox(height: 22),

              // All Permitted Modules
              Text(
                'Your Modules',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor),
              ),
              const SizedBox(height: 10),
              _buildPermittedModulesList(isDark),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _periodChip(String key, String label) {
    final selected = _period == key;
    return InkWell(
      onTap: () {
        if (_period == key) return;
        setState(() => _period = key);
        _fetchStats();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildCashRegisterCard(bool isDark) {
    final cs = _cashSummary;
    final cashAmt = cs != null
        ? (cs.isClosed ? (cs.session?.actualClosingCash ?? cs.expectedCash) : cs.expectedCash)
        : 0.0;
    final onlineAmt = cs?.netOnline ?? 0.0;

    return InkWell(
      onTap: () => _pushRouteAndRefresh(AppRoutes.cashRegister),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withOpacity(0.28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.point_of_sale_rounded, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cash & Money Register',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    cs == null
                        ? 'Tap to open today\'s cash register'
                        : 'Cash: ₹${cashAmt.toStringAsFixed(0)}  •  Online: ₹${onlineAmt.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

  Widget _buildSummarySection(bool isDark, Color textColor, Color mutedColor) {
    final repairs = _stats['repairs'] is Map ? Map<String, dynamic>.from(_stats['repairs']) : null;
    final sales = _stats['sales'] is Map ? Map<String, dynamic>.from(_stats['sales']) : null;
    final used = _stats['used_mobiles'] is Map ? Map<String, dynamic>.from(_stats['used_mobiles']) : null;
    final purchases = _stats['purchases'] is Map ? Map<String, dynamic>.from(_stats['purchases']) : null;
    final expenses = _stats['expenses'] is Map ? Map<String, dynamic>.from(_stats['expenses']) : null;
    final customers = _stats['customers'] is Map ? Map<String, dynamic>.from(_stats['customers']) : null;

    final cards = <Widget>[];

    if (_hasPerm('repairs')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Repairs & Job Cards',
          icon: Icons.build_circle_rounded,
          color: const Color(0xFF2563EB),
          mainValue: '${repairs?['total'] ?? 0} Jobs',
          subtitle:
              'Pending: ${repairs?['pending'] ?? 0} • In Progress: ${repairs?['in_progress'] ?? 0} • Ready: ${repairs?['ready'] ?? 0}',
          onTap: () => _openTabOrRoute('repairs', AppRoutes.repairs),
        ),
      );
    }

    if (_hasPerm('sales')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Sales & Invoices',
          icon: Icons.receipt_long_rounded,
          color: const Color(0xFF059669),
          mainValue: '₹${((sales?['total_amount'] ?? 0) as num).toStringAsFixed(0)}',
          subtitle: '${sales?['count'] ?? 0} invoices ${_period == 'today' ? 'today' : 'this month'}',
          onTap: () => _openTabOrRoute('sales', AppRoutes.sales),
        ),
      );
    }

    if (_hasPerm('expenses')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Daily Expenses',
          icon: Icons.money_off_csred_rounded,
          color: const Color(0xFFE11D48),
          mainValue: '₹${((expenses?['total_amount'] ?? 0) as num).toStringAsFixed(0)}',
          subtitle: '${expenses?['count'] ?? 0} entries ${_period == 'today' ? 'today' : 'this month'}',
          onTap: () => _pushRouteAndRefresh(AppRoutes.expenses),
        ),
      );
    }

    if (_hasPerm('used_mobiles')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Used Mobiles',
          icon: Icons.phone_android_rounded,
          color: const Color(0xFF7C3AED),
          mainValue: '${used?['in_stock_count'] ?? 0} In Stock',
          subtitle: '${used?['sold_count'] ?? 0} sold ${_period == 'today' ? 'today' : 'this month'}',
          onTap: () => _openTabOrRoute('used_mobiles', AppRoutes.usedMobiles),
        ),
      );
    }

    if (_hasPerm('purchases')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Stock & Purchases',
          icon: Icons.inventory_2_rounded,
          color: const Color(0xFF0D9488),
          mainValue: '₹${((purchases?['total_amount'] ?? 0) as num).toStringAsFixed(0)}',
          subtitle: '${purchases?['count'] ?? 0} purchase orders',
          onTap: () => _openTabOrRoute('purchases', AppRoutes.purchases),
        ),
      );
    }

    if (_hasPerm('customers')) {
      cards.add(
        _summaryCard(
          isDark: isDark,
          title: 'Customers Directory',
          icon: Icons.people_alt_rounded,
          color: const Color(0xFF0284C7),
          mainValue: '${customers?['total'] ?? 0} Customers',
          subtitle: 'Tap to view or add customers',
          onTap: () => _pushRouteAndRefresh(AppRoutes.customers),
        ),
      );
    }

    if (cards.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          'No module permissions assigned yet. Contact your shop owner.',
          style: TextStyle(color: mutedColor, fontSize: 13),
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      children: cards
          .map((c) => Padding(padding: const EdgeInsets.only(bottom: 10), child: c))
          .toList(),
    );
  }

  Widget _summaryCard({
    required bool isDark,
    required String title,
    required IconData icon,
    required Color color,
    required String mainValue,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(mainValue, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: color),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionsGrid(bool isDark) {
    final actions = <Widget>[];

    if (_hasPerm('repairs')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'New Repair',
        icon: Icons.build_rounded,
        color: const Color(0xFF2563EB),
        onTap: () => _pushRouteAndRefresh(AppRoutes.createRepair),
      ));
    }
    if (_hasPerm('sales')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'New Sale',
        icon: Icons.point_of_sale_outlined,
        color: const Color(0xFF059669),
        onTap: () => _pushRouteAndRefresh(AppRoutes.createSale),
      ));
    }
    if (_hasPerm('expenses')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'Add Expense',
        icon: Icons.money_off_csred_rounded,
        color: const Color(0xFFE11D48),
        onTap: () => _pushRouteAndRefresh(AppRoutes.addExpense),
      ));
    }
    if (_hasPerm('cash_register')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'Cash Entry',
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFF0D9488),
        onTap: () => _pushRouteAndRefresh(AppRoutes.cashRegister),
      ));
    }
    if (_hasPerm('used_mobiles')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'Buy Used',
        icon: Icons.phone_android_rounded,
        color: const Color(0xFF7C3AED),
        onTap: () => _pushRouteAndRefresh(AppRoutes.buyUsedMobile),
      ));
    }
    if (_hasPerm('purchases')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'Add Purchase',
        icon: Icons.add_shopping_cart_rounded,
        color: Colors.purple,
        onTap: () => _pushRouteAndRefresh(AppRoutes.addPurchase),
      ));
    }
    if (_hasPerm('customers')) {
      actions.add(_quickActionTile(
        isDark: isDark,
        label: 'Add Customer',
        icon: Icons.person_add_alt_1_rounded,
        color: const Color(0xFF0284C7),
        onTap: () => _pushRouteAndRefresh(AppRoutes.addCustomer),
      ));
    }

    if (actions.isEmpty) return const SizedBox.shrink();

    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.05,
      children: actions,
    );
  }

  Widget _quickActionTile({
    required bool isDark,
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermittedModulesList(bool isDark) {
    final modules = <Widget>[];

    void addModule(String title, String subtitle, IconData icon, Color color, VoidCallback onTap) {
      modules.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_hasPerm('repairs')) {
      addModule('Repairs & Job Cards', 'Manage repair tickets and status', Icons.build_circle_rounded, const Color(0xFF2563EB), () => _openTabOrRoute('repairs', AppRoutes.repairs));
    }
    if (_hasPerm('sales')) {
      addModule('Sales & Invoicing', 'Create bills and view invoices', Icons.receipt_long_rounded, const Color(0xFF059669), () => _openTabOrRoute('sales', AppRoutes.sales));
    }
    if (_hasPerm('used_mobiles')) {
      addModule('Used Mobiles', 'Second-hand mobile buy & sell', Icons.phone_android_rounded, const Color(0xFF7C3AED), () => _openTabOrRoute('used_mobiles', AppRoutes.usedMobiles));
    }
    if (_hasPerm('purchases')) {
      addModule('Stock & Purchases', 'Purchase orders and supplier entries', Icons.shopping_bag_rounded, Colors.purple, () => _openTabOrRoute('purchases', AppRoutes.purchases));
      addModule('Inventory Stock', 'Browse stock items & quantities', Icons.inventory_2_rounded, const Color(0xFF0D9488), () => _pushRouteAndRefresh(AppRoutes.inventory));
    }
    if (_hasPerm('expenses')) {
      addModule('Daily Expenses', 'Record and view shop expenses', Icons.money_off_csred_rounded, const Color(0xFFE11D48), () => _pushRouteAndRefresh(AppRoutes.expenses));
    }
    if (_hasPerm('cash_register')) {
      addModule('Cash & Money Register', 'Opening cash, online collection & day book', Icons.point_of_sale_rounded, const Color(0xFF0D9488), () => _pushRouteAndRefresh(AppRoutes.cashRegister));
    }
    if (_hasPerm('customers')) {
      addModule('Customers Directory', 'View and add shop customers', Icons.people_alt_rounded, const Color(0xFF0284C7), () => _pushRouteAndRefresh(AppRoutes.customers));
    }
    if (_isTechnician) {
      addModule('My Work & Profit', 'View technician jobs and earnings', Icons.monetization_on_rounded, Colors.orange, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TechnicianMyWorkScreen())));
    }
    addModule('My Account & Settings', 'Permissions, app lock & logout', Icons.person_rounded, AppColors.textSecondary, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffAccountScreen())));

    return Column(children: modules);
  }

  Widget _buildStaffDrawer(BuildContext context) {
    final staffName = _user?['name']?.toString() ?? 'Staff Member';
    final shopName = _shop?['name']?.toString() ?? 'MyRepairHub';
    final topPadding = MediaQuery.of(context).padding.top;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 12),
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(18, topPadding + 18, 18, 18),
            decoration: const BoxDecoration(gradient: AppColors.brandGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white24,
                  child: Icon(Icons.person_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 10),
                Text(staffName, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                Text(shopName, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ],
            ),
          ),
            ListTile(
              leading: const Icon(Icons.grid_view_rounded, color: AppColors.primary),
              title: const Text('Dashboard', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.pop(context),
            ),
            if (_hasPerm('repairs'))
              ListTile(
                leading: const Icon(Icons.build_circle_rounded, color: Color(0xFF2563EB)),
                title: const Text('Repairs & Job Cards'),
                onTap: () {
                  Navigator.pop(context);
                  _openTabOrRoute('repairs', AppRoutes.repairs);
                },
              ),
            if (_hasPerm('sales'))
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded, color: Color(0xFF059669)),
                title: const Text('Sales & Invoicing'),
                onTap: () {
                  Navigator.pop(context);
                  _openTabOrRoute('sales', AppRoutes.sales);
                },
              ),
            if (_hasPerm('used_mobiles'))
              ListTile(
                leading: const Icon(Icons.phone_android_rounded, color: Color(0xFF7C3AED)),
                title: const Text('Used Mobiles'),
                onTap: () {
                  Navigator.pop(context);
                  _openTabOrRoute('used_mobiles', AppRoutes.usedMobiles);
                },
              ),
            if (_hasPerm('purchases')) ...[
              ListTile(
                leading: const Icon(Icons.shopping_bag_rounded, color: Colors.purple),
                title: const Text('Stock & Purchases'),
                onTap: () {
                  Navigator.pop(context);
                  _openTabOrRoute('purchases', AppRoutes.purchases);
                },
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_rounded, color: Color(0xFF0D9488)),
                title: const Text('Inventory Stock'),
                onTap: () {
                  Navigator.pop(context);
                  _pushRouteAndRefresh(AppRoutes.inventory);
                },
              ),
            ],
            if (_hasPerm('expenses'))
              ListTile(
                leading: const Icon(Icons.money_off_csred_rounded, color: Color(0xFFE11D48)),
                title: const Text('Daily Expenses'),
                onTap: () {
                  Navigator.pop(context);
                  _pushRouteAndRefresh(AppRoutes.expenses);
                },
              ),
            if (_hasPerm('cash_register'))
              ListTile(
                leading: const Icon(Icons.point_of_sale_rounded, color: Color(0xFF0D9488)),
                title: const Text('Cash & Money Register'),
                onTap: () {
                  Navigator.pop(context);
                  _pushRouteAndRefresh(AppRoutes.cashRegister);
                },
              ),
            if (_hasPerm('customers'))
              ListTile(
                leading: const Icon(Icons.people_alt_rounded, color: Color(0xFF0284C7)),
                title: const Text('Customers Directory'),
                onTap: () {
                  Navigator.pop(context);
                  _pushRouteAndRefresh(AppRoutes.customers);
                },
              ),
            if (_isTechnician)
              ListTile(
                leading: const Icon(Icons.monetization_on_rounded, color: Colors.orange),
                title: const Text('My Work & Profit'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const TechnicianMyWorkScreen()));
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.person_rounded, color: AppColors.textSecondary),
              title: const Text('My Account & Settings'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffAccountScreen()));
              },
            ),
          ],
        ),
      );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MenuRow(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
      ],
    );
  }
}
