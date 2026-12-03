import 'dart:async';
import '../../../core/widgets/app_shimmer.dart';
import 'package:flutter/material.dart';
import '../../../core/services/profit_visibility_service.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/inventory_repository.dart';
import '../../subscription/utils/subscription_guard.dart';
import '../models/inventory_item.dart';
import 'add_stock_dialog.dart';
import 'adjust_stock_dialog.dart';

class InventoryListScreen extends StatefulWidget {
  final bool isTab;
  const InventoryListScreen({super.key, this.isTab = false});

  @override
  State<InventoryListScreen> createState() => InventoryListScreenState();
}

class InventoryListScreenState extends State<InventoryListScreen> {
  void fetchInventory() => _fetchInventory();
  final InventoryRepository _inventoryRepository = InventoryRepository();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  List<InventoryItem> _items = [];
  InventoryMetrics? _metrics;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  int _currentPage = 1;
  int _lastPage = 1;
  int _totalItems = 0;

  String _selectedType = 'all'; // all, mobile, spare_part, accessory, other
  String _selectedStockStatus = 'all'; // all, in_stock, low_stock, out_of_stock
  String _selectedSort = 'newest'; // newest, recently_updated, oldest, stock_high, stock_low, price_high, price_low
  String _selectedDatePreset = 'all'; // all, today, 7d, this_month, custom
  String? _dateFrom;
  String? _dateTo;

  final Map<String, String> _typeLabels = {
    'all': 'All Types',
    'mobile': 'Mobiles',
    'spare_part': 'Spare Parts',
    'accessory': 'Accessories',
    'other': 'Other',
  };

  final Map<String, String> _stockStatusLabels = {
    'all': 'All Stock',
    'low_stock': 'Low Stock',
    'out_of_stock': 'Out of Stock',
  };

  final Map<String, String> _sortLabels = {
    'newest': 'Recently Added',
    'recently_updated': 'Recently Updated',
    'oldest': 'Oldest Added',
    'stock_high': 'Stock: High to Low',
    'stock_low': 'Stock: Low to High',
    'price_high': 'Price: High to Low',
    'price_low': 'Price: Low to High',
  };

  bool _hasParsedArgs = false;
  bool _isOwner = true;

  @override
  void initState() {
    super.initState();
    _isOwner = ProfitVisibilityService().isOwner;
    AuthStorage().isOwner().then((val) {
      if (mounted && _isOwner != val) setState(() => _isOwner = val);
    });
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200 &&
        !_isLoading &&
        !_isLoadingMore &&
        _currentPage < _lastPage) {
      _loadMoreInventory();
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
        if (strArgs.contains("out_of_stock") || strArgs.contains("out_stock")) {
          _selectedStockStatus = 'out_of_stock';
        } else if (strArgs.contains("low_stock")) {
          _selectedStockStatus = 'low_stock';
        } else if (strArgs.contains("in_stock")) {
          _selectedStockStatus = 'in_stock';
        } else if (_typeLabels.containsKey(strArgs)) {
          _selectedType = strArgs;
        }
      }
      _fetchInventory();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _fetchInventory();
    });
  }

  String _formatYmd(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  void _applyDatePreset(String preset, {DateTimeRange? customRange}) {
    final now = DateTime.now();
    setState(() {
      _selectedDatePreset = preset;
      if (preset == 'today') {
        _dateFrom = _formatYmd(now);
        _dateTo = _formatYmd(now);
      } else if (preset == '7d') {
        _dateFrom = _formatYmd(now.subtract(const Duration(days: 6)));
        _dateTo = _formatYmd(now);
      } else if (preset == 'this_month') {
        _dateFrom = _formatYmd(DateTime(now.year, now.month, 1));
        _dateTo = _formatYmd(now);
      } else if (preset == 'custom' && customRange != null) {
        _dateFrom = _formatYmd(customRange.start);
        _dateTo = _formatYmd(customRange.end);
      } else {
        _selectedDatePreset = 'all';
        _dateFrom = null;
        _dateTo = null;
      }
    });
    _fetchInventory();
  }

  Future<void> _openFilterSortSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Filter & Sort Stock', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _selectedSort = 'newest';
                            _selectedDatePreset = 'all';
                            _dateFrom = null;
                            _dateTo = null;
                            _selectedType = 'all';
                            _selectedStockStatus = 'all';
                          });
                          _fetchInventory();
                        },
                        child: const Text('Reset All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Sort By', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _sortLabels.entries.map((e) {
                      final selected = _selectedSort == e.key;
                      return ChoiceChip(
                        label: Text(e.value),
                        selected: selected,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(color: selected ? Colors.white : AppColors.textPrimary, fontSize: 12),
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          setState(() => _selectedSort = e.key);
                          _fetchInventory();
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Added Date Filter', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in {
                        'all': 'All Dates',
                        'today': 'Today',
                        '7d': 'Last 7 Days',
                        'this_month': 'This Month',
                      }.entries)
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: _selectedDatePreset == entry.key,
                          selectedColor: AppColors.accent,
                          labelStyle: TextStyle(color: _selectedDatePreset == entry.key ? Colors.white : AppColors.textPrimary, fontSize: 12),
                          onSelected: (_) {
                            Navigator.pop(ctx);
                            _applyDatePreset(entry.key);
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.date_range_rounded, size: 16),
                        label: Text(_selectedDatePreset == 'custom' && _dateFrom != null ? '$_dateFrom → $_dateTo' : 'Custom Range'),
                        backgroundColor: _selectedDatePreset == 'custom' ? AppColors.accent.withOpacity(0.15) : null,
                        onPressed: () async {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2022),
                            lastDate: DateTime.now().add(const Duration(days: 1)),
                            initialDateRange: (_dateFrom != null && _dateTo != null)
                                ? DateTimeRange(start: DateTime.parse(_dateFrom!), end: DateTime.parse(_dateTo!))
                                : null,
                          );
                          if (picked != null && ctx.mounted) {
                            Navigator.pop(ctx);
                            _applyDatePreset('custom', customRange: picked);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _fetchInventory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 1;
    });

    try {
      final response = await _inventoryRepository.getInventory(
        search: _searchController.text.trim(),
        itemType: _selectedType,
        stockStatus: _selectedStockStatus,
        sort: _selectedSort,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        page: 1,
        perPage: 20,
      );

      if (mounted) {
        if (response.success && response.data != null) {
          setState(() {
            _items = response.data!.items;
            _metrics = response.data!.metrics;
            _currentPage = response.data!.currentPage;
            _lastPage = response.data!.lastPage;
            _totalItems = response.data!.total;
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage = response.message;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMoreInventory() async {
    if (_isLoadingMore || _currentPage >= _lastPage) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      final response = await _inventoryRepository.getInventory(
        search: _searchController.text.trim(),
        itemType: _selectedType,
        stockStatus: _selectedStockStatus,
        sort: _selectedSort,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        page: nextPage,
        perPage: 20,
      );

      if (mounted) {
        if (response.success && response.data != null) {
          setState(() {
            _items.addAll(response.data!.items);
            _currentPage = response.data!.currentPage;
            _lastPage = response.data!.lastPage;
            _totalItems = response.data!.total;
            _isLoadingMore = false;
          });
        } else {
          setState(() => _isLoadingMore = false);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _openAddStock(InventoryItem item) async {
    final updatedItem = await AddStockDialog.show(context, item: item);

    if (updatedItem != null) {
      _fetchInventory();
    }
  }

  Future<void> _openAdjustStock(InventoryItem item) async {
    final updatedItem = await showDialog<InventoryItem>(
      context: context,
      builder: (ctx) => AdjustStockDialog(item: item),
    );

    if (updatedItem != null) {
      _fetchInventory();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content = Column(
      children: [
        // 1. Metrics Header Card Bar
        if (_metrics != null)
          Container(
            color: AppColors.primary,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _buildSummaryMetric(
                    title: 'Total Items',
                    value: _metrics!.totalItems.toString(),
                    icon: Icons.inventory_2_rounded,
                    color: Colors.lightBlueAccent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() => _selectedStockStatus = 'low_stock');
                      _fetchInventory();
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: _buildSummaryMetric(
                      title: 'Low Stock',
                      value: _metrics!.lowStockCount.toString(),
                      icon: Icons.warning_amber_rounded,
                      color: Colors.amberAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() => _selectedStockStatus = 'out_of_stock');
                      _fetchInventory();
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: _buildSummaryMetric(
                      title: 'Out of Stock',
                      value: _metrics!.outOfStockCount.toString(),
                      icon: Icons.highlight_off_rounded,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
                if (_isOwner) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryMetric(
                      title: 'Stock Value',
                      value: '\u{20B9}${_metrics!.totalStockValue.toStringAsFixed(0)}',
                      icon: Icons.account_balance_wallet_rounded,
                      color: Colors.lightGreenAccent,
                    ),
                  ),
                ],
              ],
            ),
          ),

        // 2. Search Box + Filter/Sort Button
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: AppColors.primary,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search Name, SKU, Brand, Model, IMEI...',
                    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, color: AppColors.textMuted),
                            onPressed: () {
                              _debounceTimer?.cancel();
                              _searchController.clear();
                              _fetchInventory();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: (_selectedDatePreset != 'all' || _selectedSort != 'newest')
                    ? Colors.amber.shade400
                    : Colors.white,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: _openFilterSortSheet,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      Icons.tune_rounded,
                      color: (_selectedDatePreset != 'all' || _selectedSort != 'newest')
                          ? Colors.black87
                          : AppColors.primary,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2.5 Active Context Filter Banner
        if (_selectedStockStatus != 'all' || _selectedType != 'all' || _selectedDatePreset != 'all' || _selectedSort != 'newest')
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primary.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.filter_alt_rounded, color: AppColors.primary, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [
                      if (_selectedStockStatus != 'all') _stockStatusLabels[_selectedStockStatus] ?? _selectedStockStatus,
                      if (_selectedType != 'all') _typeLabels[_selectedType] ?? _selectedType,
                      if (_selectedDatePreset != 'all') (_dateFrom != null ? '$_dateFrom to $_dateTo' : _selectedDatePreset),
                      if (_selectedSort != 'newest') 'Sort: ${_sortLabels[_selectedSort] ?? _selectedSort}',
                    ].join(' • '),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedStockStatus = 'all';
                      _selectedType = 'all';
                      _selectedSort = 'newest';
                      _selectedDatePreset = 'all';
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    _fetchInventory();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Clear Filter', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        SizedBox(width: 4),
                        Icon(Icons.close_rounded, color: Colors.white, size: 13),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

        // 3. Filter Chips Row
        Container(
          height: 48,
          color: Colors.white,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              ..._typeLabels.entries.map((entry) {
                final isSelected = _selectedType == entry.key;
                return Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedType = entry.key);
                        _fetchInventory();
                      }
                    },
                    selectedColor: AppColors.primary,
                    backgroundColor: Colors.grey.shade100,
                    labelStyle: TextStyle(color: isSelected ? Colors.white : AppColors.textSecondary, fontSize: 12),
                  ),
                );
              }),
              const SizedBox(width: 8),
              ..._stockStatusLabels.entries.map((entry) {
                final isSelected = _selectedStockStatus == entry.key;
                return Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedStockStatus = entry.key);
                        _fetchInventory();
                      }
                    },
                    selectedColor: AppColors.accent,
                    backgroundColor: Colors.grey.shade100,
                    labelStyle: TextStyle(color: isSelected ? Colors.white : AppColors.textSecondary, fontSize: 12),
                  ),
                );
              }),
            ],
          ),
        ),
        const Divider(height: 1),

        // 4. Inventory List
        Expanded(
          child: _isLoading
              ? AppShimmer.listLoading()
              : _errorMessage != null
                  ? AppEmptyState(
                      icon: Icons.error_outline,
                      title: 'Unable to Load Inventory',
                      description: _errorMessage!,
                      actionLabel: 'Retry',
                      onActionPressed: _fetchInventory,
                    )
                  : _items.isEmpty
                      ? AppEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'No inventory items yet',
                          description: 'Add parts, accessories, or products to track stock and add to repair jobs.',
                          actionLabel: '+ Add Item',
                          onActionPressed: () async {
                            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'add inventory items');
                            if (!ok || !context.mounted) return;
                            await Navigator.pushNamed(context, AppRoutes.addInventoryItem);
                            _fetchInventory();
                          },
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchInventory,
                          child: ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(16),
                            itemCount: _items.length + 1,
                            itemBuilder: (context, index) {
                              if (index == _items.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Column(
                                    children: [
                                      Text(
                                        'Showing ${_items.length} of $_totalItems items',
                                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                      ),
                                      if (_currentPage < _lastPage) ...[
                                        const SizedBox(height: 8),
                                        _isLoadingMore
                                            ? const SizedBox(
                                                height: 24,
                                                width: 24,
                                                child: CircularProgressIndicator(strokeWidth: 2),
                                              )
                                            : OutlinedButton.icon(
                                                onPressed: _loadMoreInventory,
                                                icon: const Icon(Icons.expand_more_rounded, size: 18),
                                                label: const Text('Load More Stock'),
                                              ),
                                      ],
                                    ],
                                  ),
                                );
                              }
                              final item = _items[index];

                              String statusLabel = 'In Stock';
                              Color statusColor = Colors.green.shade700;
                              if (item.isOutOfStock) {
                                statusLabel = 'Out of Stock';
                                statusColor = Colors.red.shade700;
                              } else if (item.isLowStock) {
                                statusLabel = 'Low Stock (${item.currentStock})';
                                statusColor = Colors.amber.shade900;
                              }

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: CustomCard(
                                  onTap: () async {
                                    final res = await Navigator.pushNamed(
                                      context,
                                      AppRoutes.inventoryDetails,
                                      arguments: item,
                                    );
                                    if (res == true) _fetchInventory();
                                  },
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.name,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          StatusBadge(
                                            label: statusLabel.toUpperCase(),
                                            backgroundColor: statusColor.withOpacity(0.12),
                                            textColor: statusColor,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Type: ${item.itemType.replaceAll('_', ' ').toUpperCase()} • Category: ${item.category}',
                                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                            ),
                                          ),
                                          if (item.createdAt != null && item.createdAt!.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Icon(Icons.calendar_today_outlined, size: 11, color: Colors.grey.shade600),
                                            const SizedBox(width: 3),
                                            Text(
                                              item.createdAt!,
                                              style: TextStyle(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (item.brand != null || item.model != null || item.sku != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${item.brand ?? ''} ${item.model ?? ''} ${item.sku != null ? '(SKU: ${item.sku})' : ''}'.trim(),
                                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      const Divider(height: 1),
                                      const SizedBox(height: 8),
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: Colors.blue.shade50,
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: Colors.blue.shade200),
                                                      ),
                                                      child: Text(
                                                        'Total: ${item.totalStock} ${item.unit}',
                                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blue.shade900),
                                                      ),
                                                    ),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: item.isOutOfStock ? Colors.red.shade50 : (item.isLowStock ? Colors.amber.shade50 : Colors.green.shade50),
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: item.isOutOfStock ? Colors.red.shade200 : (item.isLowStock ? Colors.amber.shade300 : Colors.green.shade300)),
                                                      ),
                                                      child: Text(
                                                        'Remaining: ${item.currentStock} ${item.unit}',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.bold,
                                                          color: item.isOutOfStock ? Colors.red.shade900 : (item.isLowStock ? Colors.amber.shade900 : Colors.green.shade900),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                ValueListenableBuilder<bool>(
                                                  valueListenable: ProfitVisibilityService().isHiddenNotifier,
                                                  builder: (context, _, __) {
                                                    final buyStr = ProfitVisibilityService().format(item.purchasePrice);
                                                    return Text(
                                                      _isOwner
                                                          ? (item.taxRate > 0
                                                              ? 'Buy: $buyStr | Sell: \u{20B9}${item.sellingPrice.toStringAsFixed(2)} \u2022 ${item.taxRate.toStringAsFixed(item.taxRate % 1 == 0 ? 0 : 1)}% GST (${item.taxType == 'inclusive' ? 'Incl' : 'Excl'})'
                                                              : 'Buy: $buyStr | Sell: \u{20B9}${item.sellingPrice.toStringAsFixed(2)}')
                                                          : (item.taxRate > 0
                                                              ? 'Price: \u{20B9}${item.sellingPrice.toStringAsFixed(2)} \u2022 ${item.taxRate.toStringAsFixed(item.taxRate % 1 == 0 ? 0 : 1)}% GST (${item.taxType == 'inclusive' ? 'Incl' : 'Excl'})'
                                                              : 'Price: \u{20B9}${item.sellingPrice.toStringAsFixed(2)}'),
                                                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Row(
                                            children: [
                                              OutlinedButton.icon(
                                                onPressed: () => _openAddStock(item),
                                                icon: const Icon(Icons.add_rounded, size: 14),
                                                label: const Text('Stock', style: TextStyle(fontSize: 11)),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.green.shade800,
                                                  side: BorderSide(color: Colors.green.shade400),
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              IconButton(
                                                icon: const Icon(Icons.published_with_changes_rounded, size: 18, color: AppColors.primary),
                                                onPressed: () => _openAdjustStock(item),
                                                tooltip: 'Stock Adjustment',
                                              ),
                                            ],
                                          ),
                                        ],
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
    );

    if (widget.isTab) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: content,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab_inventory_tab',
          onPressed: () async {
            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'manage inventory items');
            if (!ok || !context.mounted) return;
            final result = await Navigator.pushNamed(context, AppRoutes.addInventoryItem);
            if (result == true) _fetchInventory();
          },
          backgroundColor: AppColors.accent,
          icon: const Icon(Icons.add_box_rounded, color: Colors.white),
          label: const Text('Add Item', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Inventory & Stock'),
        backgroundColor: AppColors.primary,
        elevation: 0,
        actions: [
          const ProfitVisibilityToggle(),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'manage inventory items');
              if (!ok || !context.mounted) return;
              final result = await Navigator.pushNamed(context, AppRoutes.addInventoryItem);
              if (result == true) _fetchInventory();
            },
          ),
        ],
      ),
      body: content,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_inventory_list',
        onPressed: () async {
          final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'manage inventory items');
          if (!ok || !context.mounted) return;
          final result = await Navigator.pushNamed(context, AppRoutes.addInventoryItem);
          if (result == true) _fetchInventory();
        },
        backgroundColor: AppColors.accent,
        icon: const Icon(Icons.add_box_rounded, color: Colors.white),
        label: const Text('Add Item', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildSummaryMetric({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 10, color: Colors.white70, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}
