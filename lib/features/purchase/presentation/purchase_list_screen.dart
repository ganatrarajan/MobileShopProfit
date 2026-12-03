import 'dart:async';
import '../../../core/widgets/app_shimmer.dart';
import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/date_range_empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../inventory/presentation/inventory_list_screen.dart';
import '../data/purchase_repository.dart';
import '../models/purchase.dart';
import 'add_purchase_screen.dart';
import 'purchase_details_screen.dart';
import 'vendor_list_screen.dart';

class PurchaseListScreen extends StatefulWidget {
  const PurchaseListScreen({super.key});

  @override
  State<PurchaseListScreen> createState() => PurchaseListScreenState();
}

class PurchaseListScreenState extends State<PurchaseListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final GlobalKey<InventoryListScreenState> _inventoryKey = GlobalKey<InventoryListScreenState>();
  final GlobalKey<VendorListScreenState> _vendorKey = GlobalKey<VendorListScreenState>();

  final PurchaseRepository _repository = PurchaseRepository();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  List<Purchase> _purchases = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  int _lastPage = 1;
  int _totalCount = 0;
  String _paymentStatusFilter = 'all';

  // Date Filtering state
  String _datePreset = 'this_month'; // default: 'this_month'
  DateTimeRange? _customDateRange;

  double _totalAmount = 0.0;
  double _totalPaid = 0.0;
  double _totalOutstanding = 0.0;
  bool _hasParsedArgs = false;

  void applyDateFilter(String period, DateTimeRange? customRange) {
    if (_datePreset != period || _customDateRange != customRange) {
      setState(() {
        _datePreset = period;
        _customDateRange = customRange;
      });
      fetchPurchases();
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200 &&
        !_isLoading &&
        !_isLoadingMore &&
        _currentPage < _lastPage) {
      _loadMorePurchases();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasParsedArgs) {
      _hasParsedArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args != null) {
        final strArgs = args.toString().toLowerCase();
        if (strArgs.contains('vendor')) {
          _tabController.index = 2;
        } else if (strArgs.contains('inventory') || strArgs.contains('stock')) {
          _tabController.index = 1;
        }
        if (args is Map) {
          if (args.containsKey('tab')) {
            final tab = args['tab'].toString().toLowerCase();
            if (tab == 'vendor' || tab == 'vendors') {
              _tabController.index = 2;
            } else if (tab == 'inventory' || tab == 'stock') {
              _tabController.index = 1;
            }
          }
          if (args.containsKey('period')) {
            _datePreset = args['period'].toString();
          }
          if (args.containsKey('customRange') && args['customRange'] is DateTimeRange) {
            _customDateRange = args['customRange'] as DateTimeRange;
          }
        } else {
          if (strArgs.contains('unpaid') || strArgs.contains('pending') || strArgs.contains('vendor_dues') || strArgs.contains('due')) {
            _paymentStatusFilter = 'pending';
            _datePreset = 'all_time';
          } else if (strArgs.contains('paid')) {
            _paymentStatusFilter = 'paid';
            _datePreset = 'all_time';
          } else if (strArgs.contains('partial')) {
            _paymentStatusFilter = 'partial';
            _datePreset = 'all_time';
          }
        }
      }
      fetchPurchases();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      fetchPurchases();
    });
  }

  String? get _dateFrom => DateHelper.getDateRangeForPreset(_datePreset, customRange: _customDateRange).dateFrom;
  String? get _dateTo => DateHelper.getDateRangeForPreset(_datePreset, customRange: _customDateRange).dateTo;

  String get _dateFilterLabel {
    switch (_datePreset) {
      case 'today':
        return 'Today';
      case 'yesterday':
        return 'Yesterday';
      case 'this_week':
        return 'This Week';
      case 'this_month':
        return 'This Month';
      case 'last_month':
        return 'Last Month';
      case 'this_year':
        return 'This Year';
      case 'custom':
        if (_customDateRange != null) {
          final s = _customDateRange!.start;
          final e = _customDateRange!.end;
          return '${s.day}/${s.month} - ${e.day}/${e.month}';
        }
        return 'Custom';
      case 'all_time':
      default:
        return 'All Time';
    }
  }

  void _showDateFilterBottomSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: AppColors.primary),
                    SizedBox(width: 8),
                    Text('Select Date Filter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.all_inclusive_rounded),
                  title: const Text('All Time'),
                  trailing: _datePreset == 'all_time' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'all_time');
                    fetchPurchases();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.today_rounded),
                  title: const Text('Today'),
                  trailing: _datePreset == 'today' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'today');
                    fetchPurchases();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('Yesterday'),
                  trailing: _datePreset == 'yesterday' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'yesterday');
                    fetchPurchases();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_view_month_rounded),
                  title: const Text('This Month'),
                  trailing: _datePreset == 'this_month' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'this_month');
                    fetchPurchases();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.date_range_rounded),
                  title: const Text('Custom Date Range...'),
                  trailing: _datePreset == 'custom' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () async {
                    Navigator.pop(ctx);
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                      initialDateRange: _customDateRange,
                    );
                    if (picked != null) {
                      setState(() {
                        _customDateRange = picked;
                        _datePreset = 'custom';
                      });
                      fetchPurchases();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> fetchPurchases() async {
    setState(() {
      _isLoading = true;
      _currentPage = 1;
    });

    final response = await _repository.getPurchases(
      search: _searchController.text.trim(),
      paymentStatus: _paymentStatusFilter == 'all' ? null : _paymentStatusFilter,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      page: 1,
      perPage: 20,
    );

    if (mounted) {
      setState(() => _isLoading = false);

      if (response.success && response.data != null) {
        final res = response.data!;
        setState(() {
          _purchases = res.purchases;
          _totalAmount = res.totalAmount;
          _totalPaid = res.totalPaid;
          _totalOutstanding = res.totalOutstanding;
          _currentPage = res.currentPage;
          _lastPage = res.lastPage;
          _totalCount = res.totalCount;
        });
      }
    }
  }

  Future<void> _loadMorePurchases() async {
    if (_isLoadingMore || _currentPage >= _lastPage) return;
    setState(() => _isLoadingMore = true);

    final response = await _repository.getPurchases(
      search: _searchController.text.trim(),
      paymentStatus: _paymentStatusFilter == 'all' ? null : _paymentStatusFilter,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      page: _currentPage + 1,
      perPage: 20,
    );

    if (mounted) {
      setState(() => _isLoadingMore = false);
      if (response.success && response.data != null) {
        final res = response.data!;
        setState(() {
          _purchases.addAll(res.purchases);
          _currentPage = res.currentPage;
          _lastPage = res.lastPage;
          _totalCount = res.totalCount;
        });
      }
    }
  }

  void _openAddPurchase() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddPurchaseScreen()),
    );
    if (result == true) {
      fetchPurchases();
    }
  }

  void _openVendorList() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const VendorListScreen()),
    );
  }

  void _openInventory() {
    Navigator.pushNamed(context, AppRoutes.inventory);
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color text;
    final s = status.toLowerCase();
    if (s == 'paid') {
      bg = Colors.green.shade100;
      text = Colors.green.shade800;
    } else if (s == 'partial') {
      bg = Colors.amber.shade100;
      text = Colors.amber.shade900;
    } else {
      bg = Colors.red.shade100;
      text = Colors.red.shade800;
    }
    return StatusBadge(
      label: status.toUpperCase(),
      backgroundColor: bg,
      textColor: text,
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Purchases & Stock', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: () {
              if (_tabController.index == 0) {
                fetchPurchases();
              } else if (_tabController.index == 1) {
                _inventoryKey.currentState?.fetchInventory();
              } else {
                _vendorKey.currentState?.fetchVendors();
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          indicatorWeight: 3.5,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
          tabs: const [
            Tab(
              icon: Icon(Icons.shopping_bag_rounded, size: 18),
              text: 'Purchases',
            ),
            Tab(
              icon: Icon(Icons.inventory_2_rounded, size: 18),
              text: 'Stock',
            ),
            Tab(
              icon: Icon(Icons.storefront_rounded, size: 18),
              text: 'Vendors',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPurchasesTab(),
          InventoryListScreen(key: _inventoryKey, isTab: true),
          VendorListScreen(key: _vendorKey, isTab: true),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              heroTag: 'fab_purchase_list',
              backgroundColor: AppColors.primary,
              onPressed: _openAddPurchase,
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: const Text('Add Purchase', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildPurchasesTab() {
    return Column(
      children: [
        // COMPACT SUMMARY & FILTER HEADER
        Container(
          color: AppColors.primary,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      title: 'Purchases',
                      value: '\u20B9${_totalAmount.toStringAsFixed(0)}',
                      icon: Icons.shopping_bag_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'Paid',
                      value: '\u20B9${_totalPaid.toStringAsFixed(0)}',
                      icon: Icons.check_circle_rounded,
                      color: Colors.greenAccent.shade200,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'Outstanding',
                      value: '\u20B9${_totalOutstanding.toStringAsFixed(0)}',
                      icon: Icons.pending_actions_rounded,
                      color: Colors.amberAccent.shade200,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 1. Search Bar - Full Width for displaying full numbers & vendor names
              SizedBox(
                height: 40,
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) {
                    _debounceTimer?.cancel();
                    fetchPurchases();
                  },
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  decoration: InputDecoration(
                    hintText: 'Search purchase #, vendor, phone...',
                    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 18),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, color: AppColors.textMuted, size: 18),
                            onPressed: () {
                              _debounceTimer?.cancel();
                              _searchController.clear();
                              fetchPurchases();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // 2. Filters Row (Date Filter & Status Filter)
              Row(
                children: [
                  // DATE FILTER BUTTON
                  Expanded(
                    child: InkWell(
                      onTap: _showDateFilterBottomSheet,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 15),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _dateFilterLabel,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down_rounded, color: Colors.white, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // STATUS FILTER DROPDOWN
                  Expanded(
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _paymentStatusFilter,
                          isExpanded: true,
                          icon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.primary, size: 18),
                          style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w600),
                          items: const [
                            DropdownMenuItem(value: 'all', child: Text('All Status')),
                            DropdownMenuItem(value: 'paid', child: Text('Paid')),
                            DropdownMenuItem(value: 'partial', child: Text('Partial')),
                            DropdownMenuItem(value: 'pending', child: Text('Due')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _paymentStatusFilter = val);
                              fetchPurchases();
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // LIST OF PURCHASES
        Expanded(
          child: _isLoading
              ? AppShimmer.listLoading()
              : _purchases.isEmpty
                  ? DateRangeEmptyState(
                      icon: Icons.shopping_bag_outlined,
                      entityName: 'Purchases',
                      datePreset: _datePreset,
                      dateFilterLabel: _dateFilterLabel,
                      hasActiveSearchOrFilter: _searchController.text.isNotEmpty || _paymentStatusFilter != 'all',
                      onResetFilters: () {
                        setState(() {
                          _searchController.clear();
                          _paymentStatusFilter = 'all';
                          _datePreset = 'all_time';
                        });
                        fetchPurchases();
                      },
                      onSelectDatePreset: (preset) {
                        setState(() {
                          _datePreset = preset;
                          _customDateRange = null;
                        });
                        fetchPurchases();
                      },
                      createActionLabel: '+ Add Purchase',
                      onCreateAction: _openAddPurchase,
                    )
                  : RefreshIndicator(
                      onRefresh: fetchPurchases,
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        itemCount: _purchases.length + 1,
                        itemBuilder: (context, index) {
                          if (index == _purchases.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                children: [
                                  Text(
                                    'Showing ${_purchases.length} of $_totalCount purchases',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                  if (_currentPage < _lastPage) ...[
                                    const SizedBox(height: 8),
                                    _isLoadingMore
                                        ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                        : OutlinedButton.icon(
                                            onPressed: _loadMorePurchases,
                                            icon: const Icon(Icons.expand_more_rounded, size: 18),
                                            label: const Text('Load More Purchases'),
                                          ),
                                  ],
                                ],
                              ),
                            );
                          }
                          final p = _purchases[index];
                          final formattedDate = DateHelper.formatDate(p.purchaseDate.toIso8601String());
                          final itemsSummary = p.items.isNotEmpty
                              ? p.items.map((i) => '${i.itemName} (x${i.quantity})').join(', ')
                              : null;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 1.5,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '#${p.purchaseNumber}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                                  ),
                                  _buildStatusBadge(p.paymentStatus),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(p.vendorName, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary, fontSize: 13)),
                                  const SizedBox(height: 2),
                                  Text('Date: $formattedDate     ${p.items.length} item(s)', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                  if (itemsSummary != null) ...[
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.purple.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.purple.shade100),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.inventory_2_outlined, size: 12, color: Colors.purple),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              'Items: $itemsSummary',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.purple.shade900),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        p.taxAmount > 0
                                            ? 'Total: \u20B9${p.grandTotal.toStringAsFixed(2)} (${p.taxRate.toStringAsFixed(p.taxRate % 1 == 0 ? 0 : 1)}% GST)'
                                            : 'Total: \u20B9${p.grandTotal.toStringAsFixed(2)}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                      ),
                                      Text('Paid: \u20B9${p.amountPaid.toStringAsFixed(2)}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600, fontSize: 12)),
                                      Text('Due: \u20B9${p.outstandingAmount.toStringAsFixed(2)}', style: TextStyle(color: p.outstandingAmount > 0 ? AppColors.error : AppColors.success, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ],
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchase: p)),
                                );
                                fetchPurchases();
                              },
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
