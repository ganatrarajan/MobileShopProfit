import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../data/purchase_repository.dart';
import '../models/vendor.dart';
import 'vendor_details_screen.dart';
import 'widgets/quick_add_vendor_modal.dart';

class VendorListScreen extends StatefulWidget {
  final bool isTab;
  const VendorListScreen({super.key, this.isTab = false});

  @override
  State<VendorListScreen> createState() => VendorListScreenState();
}

class VendorListScreenState extends State<VendorListScreen> {
  void fetchVendors() => _fetchVendors();

  final PurchaseRepository _repository = PurchaseRepository();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  List<Vendor> _vendors = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  int _currentPage = 1;
  int _lastPage = 1;
  int _totalVendors = 0;

  String _selectedSort = 'newest';
  String _selectedDatePreset = 'all';
  String? _dateFrom;
  String? _dateTo;

  final Map<String, String> _sortLabels = {
    'newest': 'Recently Added',
    'oldest': 'Oldest Added',
    'name_asc': 'Name (A-Z)',
    'name_desc': 'Name (Z-A)',
  };

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetchVendors();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200 &&
        !_isLoading &&
        !_isLoadingMore &&
        _currentPage < _lastPage) {
      _loadMoreVendors();
    }
  }

  void _onSearchChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _fetchVendors();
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
    _fetchVendors();
  }

  Future<void> _openFilterSortSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Filter & Sort Vendors', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selectedSort = 'newest';
                        _selectedDatePreset = 'all';
                        _dateFrom = null;
                        _dateTo = null;
                      });
                      _fetchVendors();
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
                      _fetchVendors();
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
  }

  Future<void> _fetchVendors() async {
    setState(() {
      _isLoading = true;
      _currentPage = 1;
    });

    final response = await _repository.getVendors(
      search: _searchController.text.trim(),
      sort: _selectedSort,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      page: 1,
      perPage: 20,
    );

    if (mounted) {
      setState(() => _isLoading = false);

      if (response.success && response.data != null) {
        setState(() {
          _vendors = response.data!.vendors;
          _currentPage = response.data!.currentPage;
          _lastPage = response.data!.lastPage;
          _totalVendors = response.data!.totalVendors;
        });
      }
    }
  }

  Future<void> _loadMoreVendors() async {
    if (_isLoadingMore || _currentPage >= _lastPage) return;
    setState(() => _isLoadingMore = true);

    final response = await _repository.getVendors(
      search: _searchController.text.trim(),
      sort: _selectedSort,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      page: _currentPage + 1,
      perPage: 20,
    );

    if (mounted) {
      setState(() => _isLoadingMore = false);
      if (response.success && response.data != null) {
        setState(() {
          _vendors.addAll(response.data!.vendors);
          _currentPage = response.data!.currentPage;
          _lastPage = response.data!.lastPage;
          _totalVendors = response.data!.totalVendors;
        });
      }
    }
  }

  void _openAddVendor() async {
    final newVendor = await QuickAddVendorModal.show(context);
    if (newVendor != null) {
      _fetchVendors();
    }
  }

  void _openEditVendor(Vendor vendor) async {
    final updated = await QuickAddVendorModal.show(context, vendorToEdit: vendor);
    if (updated != null) {
      _fetchVendors();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          color: AppColors.primary,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) {
                    _debounceTimer?.cancel();
                    _fetchVendors();
                  },
                  decoration: InputDecoration(
                    hintText: 'Search by vendor name, phone, GST...',
                    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, color: AppColors.textMuted, size: 18),
                            onPressed: () {
                              _debounceTimer?.cancel();
                              _searchController.clear();
                              _fetchVendors();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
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
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_selectedDatePreset != 'all' || _selectedSort != 'newest')
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primary.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.filter_alt_rounded, color: AppColors.primary, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      if (_selectedDatePreset != 'all') (_dateFrom != null ? '$_dateFrom to $_dateTo' : _selectedDatePreset),
                      if (_selectedSort != 'newest') 'Sort: ${_sortLabels[_selectedSort] ?? _selectedSort}',
                    ].join(' • '),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedSort = 'newest';
                      _selectedDatePreset = 'all';
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    _fetchVendors();
                  },
                  child: const Text('Clear', style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _vendors.isEmpty
                  ? const AppEmptyState(
                      icon: Icons.people_outline_rounded,
                      title: 'No Vendors Found',
                      message: 'Tap + Add Vendor to add your mobile parts and device suppliers.',
                    )
                  : RefreshIndicator(
                      onRefresh: _fetchVendors,
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        itemCount: _vendors.length + 1,
                        itemBuilder: (context, index) {
                          if (index == _vendors.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                children: [
                                  Text(
                                    'Showing ${_vendors.length} of $_totalVendors vendors',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                  if (_currentPage < _lastPage) ...[
                                    const SizedBox(height: 8),
                                    _isLoadingMore
                                        ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                        : OutlinedButton.icon(
                                            onPressed: _loadMoreVendors,
                                            icon: const Icon(Icons.expand_more_rounded, size: 18),
                                            label: const Text('Load More Vendors'),
                                          ),
                                  ],
                                ],
                              ),
                            );
                          }
                          final v = _vendors[index];
                          final addedDate = v.createdAt != null ? DateHelper.formatDate(v.createdAt!.toIso8601String()) : null;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 1.5,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: CircleAvatar(
                                radius: 22,
                                backgroundColor: AppColors.primary.withOpacity(0.12),
                                child: Text(
                                  v.name.isNotEmpty ? v.name[0].toUpperCase() : 'V',
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 16),
                                ),
                              ),
                              title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 3),
                                  Text(
                                    'Mobile: ${v.phone}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Purchased: \u20B9${v.totalPurchase.toStringAsFixed(0)}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                  if (v.openingBalance > 0) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Opening Bal: \u20B9${v.openingBalance.toStringAsFixed(0)}',
                                      style: TextStyle(fontSize: 11.5, color: Colors.amber.shade900, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                  if (addedDate != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Added: $addedDate',
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text('Outstanding', style: TextStyle(fontSize: 10, color: AppColors.textMuted, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 2),
                                      Text(
                                        '\u20B9${v.outstandingAmount.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: v.outstandingAmount > 0 ? AppColors.error : AppColors.success,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                                    tooltip: 'Edit Vendor',
                                    onPressed: () => _openEditVendor(v),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => VendorDetailsScreen(vendor: v)),
                                );
                                _fetchVendors();
                              },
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
          heroTag: 'fab_vendor_tab',
          backgroundColor: AppColors.primary,
          onPressed: _openAddVendor,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: const Text('Add Vendor', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Vendors & Suppliers',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: _fetchVendors,
          ),
        ],
      ),
      body: content,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_vendor_list',
        backgroundColor: AppColors.primary,
        onPressed: _openAddVendor,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Add Vendor', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }
}
