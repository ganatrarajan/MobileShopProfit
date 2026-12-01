import 'dart:async';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/app_shimmer.dart';
import 'package:flutter/material.dart';
import '../../../core/services/profit_visibility_service.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/date_range_empty_state.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../settings/presentation/widgets/security_pin_dialogs.dart';
import '../../subscription/utils/subscription_guard.dart';
import '../data/sale_repository.dart';
import '../models/sale.dart';
import '../../../core/utils/whatsapp_helper.dart';
import '../../../core/widgets/whatsapp_icon.dart';
import 'sale_invoice_pdf_screen.dart';

class SalesListScreen extends StatefulWidget {
  final bool isTab;
  const SalesListScreen({super.key, this.isTab = false});

  @override
  State<SalesListScreen> createState() => SalesListScreenState();
}

class SalesListScreenState extends State<SalesListScreen> {
  final SaleRepository _saleRepository = SaleRepository();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;

  List<Sale> _sales = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _selectedStatus = 'all';
  String _selectedSaleType = 'all';

  // Date Filtering state
  String _datePreset = 'this_month'; // default: 'this_month'
  DateTimeRange? _customDateRange;

  double _totalSalesSum = 0.0;
  double _totalPaidSum = 0.0;
  double _totalDueSum = 0.0;
  double _totalCostSum = 0.0;
  double _totalNetProfitSum = 0.0;
  bool _isOwner = true;

  bool _hasParsedArgs = false;

  void applyDateFilter(String period, DateTimeRange? customRange) {
    if (_datePreset != period || _customDateRange != customRange) {
      setState(() {
        _datePreset = period;
        _customDateRange = customRange;
      });
      _fetchSales();
    }
  }

  @override
  void initState() {
    super.initState();
    _isOwner = ProfitVisibilityService().isOwner;
    AuthStorage().isOwner().then((val) {
      if (mounted && _isOwner != val) setState(() => _isOwner = val);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasParsedArgs) {
      _hasParsedArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args != null) {
        if (args is Map) {
          if (args.containsKey('search') && args['search'] != null) {
            _searchController.text = args['search'].toString();
            _datePreset = 'all_time';
          }
          if (args.containsKey('period')) {
            _datePreset = args['period'].toString();
          }
          if (args.containsKey('customRange') && args['customRange'] is DateTimeRange) {
            _customDateRange = args['customRange'] as DateTimeRange;
          }
          if (args.containsKey('search') && args['search'] != null) {
            _searchController.text = args['search'].toString();
          }
        } else {
          final strArgs = args.toString().toLowerCase();
          if (strArgs.contains('unpaid') || strArgs.contains('customer_dues') || strArgs.contains('due')) {
            _selectedStatus = 'due';
            _datePreset = 'all_time';
          } else if (strArgs.contains('partial')) {
            _selectedStatus = 'partially_paid';
            _datePreset = 'all_time';
          } else if (strArgs.contains('paid')) {
            _selectedStatus = 'paid';
            _datePreset = 'all_time';
          }
        }
      }
      _fetchSales();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _fetchSales();
    });
  }

  String get _statusFilterLabel {
    switch (_selectedStatus) {
      case 'paid':
        return 'Status: Paid';
      case 'partially_paid':
        return 'Status: Partial';
      case 'due':
        return 'Status: Due';
      case 'all':
      default:
        return 'Status: All';
    }
  }

  void _showStatusFilterBottomSheet() {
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.filter_list_rounded, color: AppColors.primary),
                        SizedBox(width: 8),
                        Text('Filter by Payment Status', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    if (_selectedStatus != 'all')
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() => _selectedStatus = 'all');
                          _fetchSales();
                        },
                        child: const Text('Reset', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(radius: 10, backgroundColor: Colors.grey),
                  title: Text(
                    'All Sales',
                    style: TextStyle(
                      fontWeight: _selectedStatus == 'all' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedStatus == 'all' ? AppColors.primary : Colors.black87,
                    ),
                  ),
                  trailing: _selectedStatus == 'all' ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedStatus = 'all');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: CircleAvatar(radius: 10, backgroundColor: Colors.green.shade700),
                  title: Text(
                    'Paid (Full)',
                    style: TextStyle(
                      fontWeight: _selectedStatus == 'paid' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedStatus == 'paid' ? AppColors.primary : Colors.black87,
                    ),
                  ),
                  trailing: _selectedStatus == 'paid' ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedStatus = 'paid');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: CircleAvatar(radius: 10, backgroundColor: Colors.orange.shade800),
                  title: Text(
                    'Partially Paid',
                    style: TextStyle(
                      fontWeight: _selectedStatus == 'partially_paid' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedStatus == 'partially_paid' ? AppColors.primary : Colors.black87,
                    ),
                  ),
                  trailing: _selectedStatus == 'partially_paid' ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedStatus = 'partially_paid');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: CircleAvatar(radius: 10, backgroundColor: Colors.red.shade700),
                  title: Text(
                    'Due / Unpaid',
                    style: TextStyle(
                      fontWeight: _selectedStatus == 'due' ? FontWeight.bold : FontWeight.normal,
                      color: _selectedStatus == 'due' ? AppColors.primary : Colors.black87,
                    ),
                  ),
                  trailing: _selectedStatus == 'due' ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedStatus = 'due');
                    _fetchSales();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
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

  void fetchSales() => _fetchSales();

  Future<void> _fetchSales() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _saleRepository.getSales(
        search: _searchController.text.trim(),
        paymentStatus: _selectedStatus,
        saleType: _selectedSaleType,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      );

      if (mounted) {
        if (response.success && response.data != null) {
          final list = response.data!;
          double salesSum = 0.0;
          double paidSum = 0.0;
          double dueSum = 0.0;
          double costSum = 0.0;
          double profitSum = 0.0;

          for (final s in list) {
            salesSum += s.grandTotal;
            paidSum += s.amountPaid;
            dueSum += s.amountDue;
            costSum += s.totalCost;
            profitSum += s.netProfit;
          }

          setState(() {
            _sales = list;
            _totalSalesSum = salesSum;
            _totalPaidSum = paidSum;
            _totalDueSum = dueSum;
            _totalCostSum = costSum;
            _totalNetProfitSum = profitSum;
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
                  leading: const Icon(Icons.today_rounded),
                  title: const Text('Today'),
                  trailing: _datePreset == 'today' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'today');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('Yesterday'),
                  trailing: _datePreset == 'yesterday' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'yesterday');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_view_month_rounded),
                  title: const Text('This Month'),
                  trailing: _datePreset == 'this_month' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'this_month');
                    _fetchSales();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.all_inclusive_rounded),
                  title: const Text('All Time'),
                  trailing: _datePreset == 'all_time' ? const Icon(Icons.check_circle, color: AppColors.accent) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _datePreset = 'all_time');
                    _fetchSales();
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
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDateRange: _customDateRange ?? DateTimeRange(
                        start: DateTime.now().subtract(const Duration(days: 7)),
                        end: DateTime.now(),
                      ),
                    );
                    if (picked != null) {
                      setState(() {
                        _datePreset = 'custom';
                        _customDateRange = picked;
                      });
                      _fetchSales();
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

  Future<void> _confirmDeleteSale(Sale sale) async {
    if (!_isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only shop admin can delete sales.'), backgroundColor: AppColors.error),
      );
      return;
    }

    final pin = await SecurityPinPromptDialog.show(
      context,
      title: 'Delete Invoice',
      message: 'Are you sure you want to delete invoice ${sale.invoiceNumber}? This action cannot be undone.\n\nEnter your 4-digit Security PIN to confirm deletion.',
      confirmLabel: 'Delete Invoice',
      isDanger: true,
      onConfirmAction: (enteredPin) => _saleRepository.deleteSale(sale.id, securityPin: enteredPin),
    );

    if (pin == null || pin.isEmpty) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invoice ${sale.invoiceNumber} deleted successfully.'),
          backgroundColor: Colors.green.shade700,
        ),
      );
      _fetchSales();
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'paid':
        return Colors.green.shade700;
      case 'partially_paid':
        return Colors.orange.shade800;
      case 'due':
      default:
        return Colors.red.shade700;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'paid':
        return 'PAID';
      case 'partially_paid':
        return 'PARTIAL';
      case 'due':
      default:
        return 'DUE';
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        // Summary Header Cards & Search
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: AppColors.primary,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildSummaryMetric(
                      title: 'Total Sales',
                      value: '₹ ${_totalSalesSum.toStringAsFixed(0)}',
                      icon: Icons.receipt_long_rounded,
                      color: Colors.white,
                      isSelected: _selectedStatus == 'all' && _selectedSaleType == 'all',
                      onTap: () {
                        setState(() {
                          _selectedStatus = 'all';
                          _selectedSaleType = 'all';
                        });
                        _fetchSales();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryMetric(
                      title: 'Collected',
                      value: '₹ ${_totalPaidSum.toStringAsFixed(0)}',
                      icon: Icons.check_circle_rounded,
                      color: Colors.greenAccent.shade400,
                      isSelected: _selectedStatus == 'paid',
                      onTap: () {
                        setState(() {
                          _selectedStatus = _selectedStatus == 'paid' ? 'all' : 'paid';
                        });
                        _fetchSales();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryMetric(
                      title: 'Total Due',
                      value: '₹ ${_totalDueSum.toStringAsFixed(0)}',
                      icon: Icons.pending_actions_rounded,
                      color: Colors.amberAccent.shade200,
                      isSelected: _selectedStatus == 'due',
                      onTap: () {
                        setState(() {
                          _selectedStatus = _selectedStatus == 'due' ? 'all' : 'due';
                        });
                        _fetchSales();
                      },
                    ),
                  ),
                ],
              ),
              // Compact Profit & Costs Breakdown Strip
              if (_isOwner) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.currency_rupee_rounded, size: 12, color: Colors.greenAccent),
                          Text('Net Profit: ', style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10)),
                          ProfitText(
                            amount: _totalNetProfitSum,
                            prefix: '₹',
                            showSign: true,
                            decimals: 0,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                          ),
                        ],
                      ),
                      const Text('|', style: TextStyle(color: Colors.white24, fontSize: 11)),
                      ValueListenableBuilder<bool>(
                        valueListenable: ProfitVisibilityService().isHiddenNotifier,
                        builder: (context, _, __) {
                          return Text(
                            'Items Cost: ${ProfitVisibilityService().format(_totalCostSum, decimals: 0)}',
                            style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10.5, fontWeight: FontWeight.bold),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              // 1. Search Field - Full Width for displaying full numbers & customer names
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  hintText: 'Search Invoice #, Customer, Mobile...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, color: AppColors.textMuted),
                          onPressed: () {
                            _debounceTimer?.cancel();
                            _searchController.clear();
                            _fetchSales();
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
              const SizedBox(height: 8),
              // 2. Filters Row (Status Filter & Date Filter)
              Row(
                children: [
                  // Status Filter Button
                  Expanded(
                    child: InkWell(
                      onTap: _showStatusFilterBottomSheet,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: _selectedStatus == 'all' ? AppColors.accent : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _selectedStatus == 'all' ? Colors.transparent : Colors.white.withOpacity(0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.filter_list_rounded,
                              color: _selectedStatus == 'all' ? Colors.white : AppColors.primary,
                              size: 15,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _statusFilterLabel,
                                style: TextStyle(
                                  color: _selectedStatus == 'all' ? Colors.white : AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              color: _selectedStatus == 'all' ? Colors.white : AppColors.primary,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Date Filter Button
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
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Date: $_dateFilterLabel',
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
                ],
              ),
            ],
          ),
        ),

        // Filter Bar (Payment Status & Sale Type)
        Container(
          height: 48,
          color: Colors.white,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              _buildFilterChip('All Sales', 'all'),
              _buildFilterChip('PAID', 'paid'),
              _buildFilterChip('PARTIAL', 'partially_paid'),
              _buildFilterChip('DUE', 'due'),
              const VerticalDivider(width: 16, indent: 4, endIndent: 4),
              _buildSaleTypeChip('All Types', 'all'),
              _buildSaleTypeChip('⚡ Quick Sales', 'quick'),
              _buildSaleTypeChip('🧾 Invoices', 'regular'),
              if (_selectedStatus != 'all' || _selectedSaleType != 'all') ...[
                const VerticalDivider(width: 16, indent: 4, endIndent: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ActionChip(
                    avatar: const Icon(Icons.close_rounded, size: 14, color: AppColors.error),
                    label: const Text('Clear Filter', style: TextStyle(color: AppColors.error, fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: Colors.red.shade50,
                    side: BorderSide(color: Colors.red.shade200),
                    onPressed: () {
                      setState(() {
                        _selectedStatus = 'all';
                        _selectedSaleType = 'all';
                      });
                      _fetchSales();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),

        // Sales List
        Expanded(
          child: _isLoading
              ? AppShimmer.listLoading()
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_errorMessage!, style: const TextStyle(color: AppColors.error)),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _fetchSales,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : _sales.isEmpty
                      ? DateRangeEmptyState(
                          icon: Icons.receipt_long_outlined,
                          entityName: 'Sales',
                          datePreset: _datePreset,
                          dateFilterLabel: _dateFilterLabel,
                          hasActiveSearchOrFilter: _searchController.text.isNotEmpty || _selectedStatus != 'all' || _selectedSaleType != 'all',
                          onResetFilters: () {
                            setState(() {
                              _searchController.clear();
                              _selectedStatus = 'all';
                              _selectedSaleType = 'all';
                              _datePreset = 'all_time';
                            });
                            _fetchSales();
                          },
                          onSelectDatePreset: (preset) {
                            setState(() {
                              _datePreset = preset;
                              _customDateRange = null;
                            });
                            _fetchSales();
                          },
                          createActionLabel: '+ Add Sale',
                          onCreateAction: () => _showCreateSaleOptions(context),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchSales,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16.0),
                            itemCount: _sales.length,
                            itemBuilder: (context, index) {
                              final sale = _sales[index];
                              final statusColor = _getStatusColor(sale.paymentStatus);
                              final statusLabel = _getStatusLabel(sale.paymentStatus);
                              final customerName = sale.customer?.name ?? (sale.customerName != null && sale.customerName!.isNotEmpty ? sale.customerName! : 'Walk-in Customer');
                              final customerMobile = sale.customer?.mobile ?? sale.customerMobile ?? '';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12.0),
                                child: CustomCard(
                                  onTap: () async {
                                    final refreshed = await Navigator.pushNamed(
                                      context,
                                      AppRoutes.saleDetails,
                                      arguments: sale,
                                    );
                                    if (refreshed == true) {
                                      _fetchSales();
                                    }
                                  },
                                  padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: sale.isQuickSale ? Colors.amber.shade900.withOpacity(0.12) : AppColors.primary.withOpacity(0.1),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      sale.isQuickSale ? '⚡ ${sale.invoiceNumber}' : sale.invoiceNumber,
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 12,
                                                        color: sale.isQuickSale ? Colors.amber.shade900 : AppColors.primary,
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Flexible(
                                                  child: Text(
                                                    DateHelper.formatSmart(sale.saleDate),
                                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              StatusBadge(
                                                label: statusLabel,
                                                backgroundColor: statusColor,
                                                textColor: Colors.white,
                                              ),
                                              if (customerMobile.isNotEmpty) ...[
                                                const SizedBox(width: 2),
                                                InkWell(
                                                  onTap: () => WhatsAppHelper.sendSaleWhatsAppMessage(context, sale),
                                                  borderRadius: BorderRadius.circular(16),
                                                  child: const Padding(
                                                    padding: EdgeInsets.all(3.0),
                                                    child: WhatsAppIcon(size: 18),
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(width: 2),
                                              InkWell(
                                                onTap: () => SaleInvoicePdfScreen.show(context, sale),
                                                borderRadius: BorderRadius.circular(16),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(3.0),
                                                  child: Icon(Icons.picture_as_pdf_rounded, size: 18, color: Colors.redAccent),
                                                ),
                                              ),
                                              if (_isOwner) ...[
                                                const SizedBox(width: 2),
                                                InkWell(
                                                  onTap: () => _confirmDeleteSale(sale),
                                                  borderRadius: BorderRadius.circular(16),
                                                  child: Padding(
                                                    padding: const EdgeInsets.all(3.0),
                                                    child: Icon(Icons.delete_outline_rounded, size: 18, color: Colors.grey.shade400),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          const Icon(Icons.person_outline_rounded, size: 16, color: AppColors.textSecondary),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              customerMobile.isNotEmpty ? '$customerName ($customerMobile)' : customerName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppColors.textPrimary),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (sale.items.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${sale.items.length} item(s): ${sale.items.map((i) => i.productName).join(', ')}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ],
                                      if ((sale.creatorName != null && sale.creatorName!.isNotEmpty) || sale.creatorRole != null) ...[
                                        const SizedBox(height: 5),
                                        Row(
                                          children: [
                                            Icon(
                                              sale.creatorRole == 'staff' ? Icons.badge_outlined : Icons.admin_panel_settings_outlined,
                                              size: 13,
                                              color: sale.creatorRole == 'staff' ? Colors.indigo.shade600 : Colors.teal.shade700,
                                            ),
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: sale.creatorRole == 'staff' ? Colors.indigo.shade50 : Colors.teal.shade50,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                sale.creatorRole == 'staff'
                                                    ? 'Created by: ${sale.creatorName ?? 'Staff'}'
                                                    : 'Created by: Admin',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: sale.creatorRole == 'staff' ? Colors.indigo.shade800 : Colors.teal.shade800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      if (sale.totalDiscount > 0) ...[
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            const Icon(Icons.local_offer_outlined, size: 13, color: Colors.green),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Discount: -₹${sale.totalDiscount.toStringAsFixed(2)}',
                                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                                            ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      _buildSaleFinancialBox(sale),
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

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Sales & Billing'),
        backgroundColor: AppColors.primary,
        elevation: 0,
        actions: [
          const ProfitVisibilityToggle(),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showCreateSaleOptions(context),
          ),
        ],
      ),
      body: content,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _showCreateSaleOptions(context),
        backgroundColor: AppColors.accent,
        icon: const Icon(Icons.add_shopping_cart_rounded, color: Colors.white),
        label: const Text('Add Sale', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  void _showCreateSaleOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose Sale Type',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 14),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.bolt_rounded, color: Colors.amber.shade900, size: 22),
                  ),
                  title: const Text('⚡ Quick Sale (Fast Checkout)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  subtitle: const Text('Instant counter billing with WhatsApp receipt'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'make quick sales');
                    if (!ok || !context.mounted) return;
                    await Navigator.pushNamed(context, AppRoutes.quickSale);
                    _fetchSales();
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 22),
                  ),
                  title: const Text('📝 Detailed Invoice Sale', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  subtitle: const Text('Multi-item invoice with customer linking & taxes'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'create sales invoices');
                    if (!ok || !context.mounted) return;
                    final res = await Navigator.pushNamed(context, AppRoutes.createSale);
                    if (res == true) _fetchSales();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSummaryMetric({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
    bool isSelected = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white.withOpacity(0.24) : Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? color : Colors.white.withOpacity(0.15),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 11,
                        color: isSelected ? Colors.white : Colors.white70,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isSelected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) {
            setState(() {
              _selectedStatus = value;
            });
            _fetchSales();
          }
        },
        selectedColor: AppColors.primary,
        backgroundColor: Colors.grey.shade100,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : AppColors.textSecondary,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildSaleTypeChip(String label, String value) {
    final isSelected = _selectedSaleType == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) {
            setState(() {
              _selectedSaleType = value;
            });
            _fetchSales();
          }
        },
        selectedColor: Colors.amber.shade900,
        backgroundColor: Colors.grey.shade100,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : AppColors.textSecondary,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildSaleFinancialBox(Sale sale) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    final double billed = sale.grandTotal;
    final double received = sale.amountPaid;
    final double due = sale.amountDue;
    final double cost = sale.totalCost;
    final double realizedProfit = sale.netProfit;
    final double margin = sale.profitMarginPercent;
    final bool hasDue = due > 0;
    final bool isUnpaid = received <= 0 && hasDue;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: hasDue
            ? (isDark ? const Color(0xFF2A1C16) : const Color(0xFFFFFDF7))
            : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasDue
              ? (isDark ? Colors.amber.shade900 : const Color(0xFFFDE68A))
              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          width: 1.0,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Line 1: Bill, Paid, and Due / Full Paid
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: MediaQuery.of(context).size.width - 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Bill: ',
                        style: TextStyle(fontSize: 11.5, color: textMutedColor, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '\u20B9${billed.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white70 : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: received > 0 ? const Color(0xFF059669) : textMutedColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Paid: ',
                        style: TextStyle(fontSize: 11.5, color: textMutedColor, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '\u20B9${received.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: received > 0 ? const Color(0xFF059669) : textColor,
                        ),
                      ),
                    ],
                  ),
                  if (hasDue)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.pending_actions_rounded, size: 11, color: Color(0xFFDC2626)),
                          const SizedBox(width: 3),
                          Text(
                            'Due: \u20B9${due.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Text(
                        'Full Paid',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF059669),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_isOwner) ...[
            const SizedBox(height: 5),
            Divider(
              height: 1,
              thickness: 0.6,
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            const SizedBox(height: 5),
            // Line 2: Purchase Cost & Realized Net Profit
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: MediaQuery.of(context).size.width - 56,
                child: ValueListenableBuilder<bool>(
                  valueListenable: ProfitVisibilityService().isHiddenNotifier,
                  builder: (context, isHidden, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shopping_bag_outlined, size: 12, color: textMutedColor),
                            const SizedBox(width: 3),
                            Text(
                              'Purchase: ',
                              style: TextStyle(fontSize: 11, color: textMutedColor),
                            ),
                            Text(
                              ProfitVisibilityService().format(cost, decimals: 0),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: textColor),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Profit: ',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isUnpaid ? AppColors.textMuted : const Color(0xFF047857),
                              ),
                            ),
                            isUnpaid
                                ? Text(
                                    ProfitVisibilityService().format(0, showSign: false, decimals: 0),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.textSecondary,
                                    ),
                                  )
                                : ProfitText(
                                    amount: realizedProfit,
                                    prefix: '₹',
                                    showSign: true,
                                    decimals: 0,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF047857),
                                    ),
                                  ),
                            if (!isHidden && !isUnpaid && margin > 0) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  '${margin.toStringAsFixed(0)}%',
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
