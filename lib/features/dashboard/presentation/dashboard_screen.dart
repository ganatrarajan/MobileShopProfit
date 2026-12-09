import 'dart:async';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/api_response.dart';
import '../../../core/widgets/app_shimmer.dart';
import '../../../core/widgets/barcode_scanner_screen.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/utils/nav_utils.dart';
import '../../../core/utils/whatsapp_helper.dart';
import '../../../core/widgets/whatsapp_icon.dart';
import '../../../core/services/profit_visibility_service.dart';
import '../../customer/data/customer_repository.dart';
import '../../customer/models/customer.dart';
import '../../device/data/device_repository.dart';
import '../../device/models/device.dart';
import 'profit_ledger_screen.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_error_mapper.dart';
import '../../../core/utils/app_feedback.dart';
import '../../../core/widgets/custom_card.dart';
import '../../profit_intelligence/data/profit_intelligence_repository.dart';
import '../../profit_intelligence/domain/profit_intelligence_models.dart';
import '../data/dashboard_repository.dart';
import '../models/dashboard_data.dart';
import 'widgets/payment_reminders_banner.dart';
import '../../subscription/utils/subscription_guard.dart';
import '../../notifications/data/notification_repository.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../referral/data/referral_repository.dart';
import '../../referral/presentation/refer_and_earn_screen.dart';
import '../../repair/data/repair_repository.dart';
import '../../repair/models/repair.dart';
import '../../sales/data/sale_repository.dart';
import '../../sales/models/sale.dart';
import '../../purchase/data/purchase_repository.dart';
import '../../../core/services/fcm_service.dart';
import '../../shop/presentation/digital_visiting_card_screen.dart';
import '../../cash_register/data/cash_register_repository.dart';
import '../../cash_register/models/cash_register_models.dart';
import 'widgets/dashboard_drawer.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int tabIndex)? onTabSelected;

  const DashboardScreen({super.key, this.onTabSelected});

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  void _navigateToTab(int tabIndex, String fallbackRoute) {
    if (widget.onTabSelected != null) {
      widget.onTabSelected!(tabIndex);
    } else {
      NavUtils.pushNamed(context, fallbackRoute);
    }
  }

  final DashboardRepository _dashboardRepository = DashboardRepository();

  String _selectedPeriod = 'this_month';
  DateTimeRange? _customDateRange;

  bool _isLoading = true;
  String? _errorMessage;
  DashboardData? _dashboardData;
  ProfitIntelligenceData? _profitAiData;
  bool _hasShownExpiryDialog = false;
  bool _hasShownDiscountDialog = false;

  String _storedShopName = '';
  String _storedOwnerName = '';
  String? _storedShopLogoUrl;
  int _unreadNotifCount = 0;

  final ReferralRepository _referralRepo = ReferralRepository();
  bool _isReferralEnabled = false;
  bool _isOwner = true;
  double _referralPoints = 0.0;
  double _referralRechargePercent = 0.0;
  double _referralSignupPoints = 0.0;
  double _referralWelcomePoints = 0.0;
  double _referralMaxRedeemPercent = 50.0;
  String _referralRewardMode = 'signup_and_recharge';
  bool _hasCheckedFirstOpenReferral = false;
  bool _showVisitingCardBanner = false;

  // --- TOP DIRECT SEARCH STATE ---
  bool _isTopSearchVisible = false; // Default hidden / closed to save vertical space
  final TextEditingController _topSearchController = TextEditingController();
  final FocusNode _topSearchFocusNode = FocusNode();
  Timer? _topSearchDebounce;
  bool _isSearchingDirectly = false;
  bool _isSearchLoading = false;
  String _searchFilterTab = 'all'; // 'all', 'repairs', 'sales', 'customers', 'devices'

  List<Device> _searchedDevices = [];
  List<Customer> _searchedCustomers = [];
  int _searchedCustomersTotal = 0;
  List<Repair> _searchedRepairs = [];
  List<Sale> _searchedSales = [];
  String? _searchError;

  final DeviceRepository _deviceRepo = DeviceRepository();
  final CustomerRepository _customerRepo = CustomerRepository();
  final RepairRepository _repairRepo = RepairRepository();
  final SaleRepository _saleRepo = SaleRepository();
  final CashRegisterRepository _cashRepo = CashRegisterRepository();
  CashRegisterSummary? _cashSummary;
  bool _hasCashRegisterAccess = false;

  Future<void> _fetchCashSummary() async {
    final allowed = await AuthStorage().hasPermission('cash_register');
    if (mounted && _hasCashRegisterAccess != allowed) {
      setState(() => _hasCashRegisterAccess = allowed);
    }
    if (!allowed) return;
    final res = await _cashRepo.getSummary();
    if (mounted && res.success && res.data != null) {
      setState(() => _cashSummary = res.data);
    }
  }

  @override
  void initState() {
    super.initState();
    _isOwner = ProfitVisibilityService().isOwner;
    AuthStorage().isOwner().then((val) {
      if (mounted && _isOwner != val) setState(() => _isOwner = val);
    });
    _loadStoredShopInfo();
    _checkVisitingCardBannerVisibility();
    fetchDashboard();
    _fetchCashSummary();
    _loadReferralStatus();
    NotificationRepository().pingAppOpen();
    FcmService().initialize(context);
  }

  @override
  void dispose() {
    _topSearchController.dispose();
    _topSearchFocusNode.dispose();
    _topSearchDebounce?.cancel();
    super.dispose();
  }

  void _onTopSearchChanged(String query) {
    final trimmed = query.trim();
    if (_topSearchDebounce?.isActive ?? false) _topSearchDebounce!.cancel();

    if (trimmed.isEmpty) {
      setState(() {
        _isSearchingDirectly = false;
        _isSearchLoading = false;
        _searchedDevices = [];
        _searchedCustomers = [];
        _searchedCustomersTotal = 0;
        _searchedRepairs = [];
        _searchedSales = [];
        _searchError = null;
      });
      return;
    }

    setState(() {
      _isSearchingDirectly = true;
      _isSearchLoading = true;
      _searchError = null;
    });

    _topSearchDebounce = Timer(const Duration(milliseconds: 500), () {
      _performTopSearch(trimmed);
    });
  }

  int _dateSortKey(String? rawDate) {
    if (rawDate == null || rawDate.trim().isEmpty) return 0;
    return DateTime.tryParse(rawDate.trim())?.millisecondsSinceEpoch ?? 0;
  }

  Future<void> _performTopSearch(String query) async {
    if (query.isEmpty) return;
    setState(() {
      _isSearchLoading = true;
      _searchError = null;
    });

    try {
      final results = await Future.wait([
        _repairRepo.getRepairs(search: query),
        _saleRepo.getSales(search: query),
        _customerRepo.getCustomersPaged(search: query, perPage: 20),
        _deviceRepo.searchDevices(search: query),
      ]);

      if (!mounted) return;

      final repairRes = results[0] as ApiResponse<List<Repair>>;
      final saleRes = results[1] as ApiResponse<List<Sale>>;
      final customerRes = results[2] as ApiResponse<CustomerListResult>;
      final deviceRes = results[3] as ApiResponse<List<Device>>;

      final repairs = List<Repair>.from(repairRes.data ?? []);
      repairs.sort((a, b) {
        final cmp = _dateSortKey(b.dateReceived.isNotEmpty ? b.dateReceived : b.createdAt)
            .compareTo(_dateSortKey(a.dateReceived.isNotEmpty ? a.dateReceived : a.createdAt));
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });

      final sales = List<Sale>.from(saleRes.data ?? []);
      sales.sort((a, b) {
        final cmp = _dateSortKey(b.saleDate.isNotEmpty ? b.saleDate : b.createdAt)
            .compareTo(_dateSortKey(a.saleDate.isNotEmpty ? a.saleDate : a.createdAt));
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });

      final customers = List<Customer>.from(customerRes.data?.customers ?? []);
      customers.sort((a, b) {
        final cmp = _dateSortKey(b.createdAt).compareTo(_dateSortKey(a.createdAt));
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });

      final devices = List<Device>.from(deviceRes.data ?? []);
      devices.sort((a, b) {
        final cmp = _dateSortKey(b.createdAt).compareTo(_dateSortKey(a.createdAt));
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });

      setState(() {
        _searchedRepairs = repairs;
        _searchedSales = sales;
        _searchedCustomers = customers;
        _searchedCustomersTotal = customerRes.data?.total ?? customers.length;
        _searchedDevices = devices;
        _isSearchLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearchLoading = false;
          _searchError = 'Error loading search results: $e';
        });
      }
    }
  }

  void _clearTopSearch() {
    _topSearchController.clear();
    if (_topSearchDebounce?.isActive ?? false) _topSearchDebounce!.cancel();
    setState(() {
      _isSearchingDirectly = false;
      _isSearchLoading = false;
      _searchedDevices = [];
      _searchedCustomers = [];
      _searchedCustomersTotal = 0;
      _searchedRepairs = [];
      _searchedSales = [];
      _searchError = null;
    });
    FocusScope.of(context).unfocus();
  }

  void _toggleTopSearch() {
    setState(() {
      _isTopSearchVisible = !_isTopSearchVisible;
      if (!_isTopSearchVisible) {
        _clearTopSearch();
      } else {
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted && _isTopSearchVisible) {
            _topSearchFocusNode.requestFocus();
          }
        });
      }
    });
  }

  void _closeTopSearchBar() {
    setState(() {
      _isTopSearchVisible = false;
      _clearTopSearch();
    });
    _topSearchFocusNode.unfocus();
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData('text/plain');
      final text = data?.text?.trim();
      if (text != null && text.isNotEmpty) {
        _topSearchController.text = text;
        _onTopSearchChanged(text);
        if (mounted) {
          AppFeedback.showSuccess(
            context,
            title: 'Pasted',
            message: 'Pasted "$text" from clipboard',
          );
        }
      } else {
        if (mounted) {
          AppFeedback.showError(
            context,
            error: 'Clipboard is empty. Copy text first to paste.',
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _scanTopSearchBarcode() async {
    final scanned = await BarcodeScannerScreen.scan(
      context,
      title: 'Scan IMEI or Barcode',
      instruction: 'Scan device IMEI sticker, phone box barcode, or repair ticket',
    );
    if (scanned != null && scanned.trim().isNotEmpty && mounted) {
      _topSearchController.text = scanned.trim();
      _onTopSearchChanged(scanned.trim());
    }
  }

  Future<void> _makeCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard'),
        duration: const Duration(seconds: 2),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  IconData _getDeviceIcon(String type) {
    switch (type.toLowerCase()) {
      case 'laptop':
        return Icons.laptop_rounded;
      case 'tablet':
        return Icons.tablet_android_rounded;
      case 'watch':
        return Icons.watch_rounded;
      case 'mobile':
      default:
        return Icons.phone_iphone_rounded;
    }
  }

  Color _getRepairStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'delivered':
        return Colors.green.shade700;
      case 'in_progress':
      case 'diagnosing':
        return Colors.blue.shade700;
      case 'pending':
        return Colors.orange.shade800;
      case 'cancelled':
      case 'unrepairable':
        return Colors.red.shade700;
      default:
        return AppColors.primary;
    }
  }

  Future<void> _loadReferralStatus() async {
    try {
      final res = await _referralRepo.getReferralSummary();
      if (!mounted || !res.success || res.data == null) return;
      final data = res.data!;
      final cfg = data['config'];
      bool enabled = false;
      double rechargePct = 0.0;
      double signupPts = 0.0;
      double welcomePts = 0.0;
      double maxRedeemPct = 50.0;
      String mode = 'signup_and_recharge';
      if (cfg is Map) {
        enabled = cfg['enabled'] == true;
        rechargePct = double.tryParse((cfg['recharge_percent'] ?? 0).toString()) ?? 0.0;
        signupPts = double.tryParse((cfg['signup_points'] ?? 0).toString()) ?? 0.0;
        welcomePts = double.tryParse((cfg['welcome_points'] ?? 0).toString()) ?? 0.0;
        maxRedeemPct = double.tryParse((cfg['max_redeem_percent'] ?? 50).toString()) ?? 50.0;
        mode = (cfg['reward_mode'] ?? 'signup_and_recharge').toString();
      }
      final pts = double.tryParse((data['points_balance'] ?? 0).toString()) ?? 0.0;

      if (mounted) {
        setState(() {
          _isReferralEnabled = enabled;
          _referralPoints = pts;
          _referralRechargePercent = rechargePct;
          _referralSignupPoints = signupPts;
          _referralWelcomePoints = welcomePts;
          _referralMaxRedeemPercent = maxRedeemPct;
          _referralRewardMode = mode;
        });
      }

      if (enabled && !_hasCheckedFirstOpenReferral) {
        _hasCheckedFirstOpenReferral = true;
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final lastShownDate = prefs.getString('referral_popup_last_shown_date');
        if (lastShownDate != todayStr) {
          await prefs.setString('referral_popup_last_shown_date', todayStr);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showFirstOpenReferralDialog();
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _openReferAndEarn() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReferAndEarnScreen()),
    );
    _loadReferralStatus();
  }

  Future<void> _checkVisitingCardBannerVisibility() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final lastDismissedDate = prefs.getString('visiting_card_banner_dismissed_date');
      // Show once a day unless already dismissed today
      if (lastDismissedDate != todayStr) {
        if (mounted) {
          setState(() {
            _showVisitingCardBanner = true;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _dismissVisitingCardBanner() async {
    setState(() {
      _showVisitingCardBanner = false;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await prefs.setString('visiting_card_banner_dismissed_date', todayStr);
    } catch (_) {}
  }

  Future<void> _openVisitingCardFromBanner() async {
    // When owner explores the feature from the banner, dismiss it for the rest of today
    _dismissVisitingCardBanner();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DigitalVisitingCardScreen()),
    );
  }

  Future<void> _fetchUnreadNotificationCount() async {
    try {
      final res = await NotificationRepository().fetchNotifications();
      if (mounted) {
        setState(() {
          _unreadNotifCount = (res['unreadCount'] is int) ? res['unreadCount'] as int : 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadStoredShopInfo() async {
    try {
      final shop = await AuthStorage().getShop();
      final user = await AuthStorage().getUser();
      if (mounted) {
        setState(() {
          if (shop != null) {
            if (shop['name'] != null && shop['name'].toString().isNotEmpty) {
              _storedShopName = shop['name'].toString();
            }
            final logo = shop['logo_url'] ?? shop['logo_path'] ?? shop['logo'];
            if (logo != null && logo.toString().isNotEmpty) {
              _storedShopLogoUrl = logo.toString();
            }
          }
          if (user != null && user['name'] != null && user['name'].toString().isNotEmpty) {
            _storedOwnerName = user['name'].toString();
          }
        });
      }
    } catch (_) {}
  }

  void _onPeriodSelected(String period) {
    setState(() {
      _selectedPeriod = period;
    });
    fetchDashboard();
    _fetchCashSummary();
  }

  Future<void> _pickCustomDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() {
        _customDateRange = picked;
        _selectedPeriod = 'custom';
      });
      fetchDashboard();
    _fetchCashSummary();
    }
  }

  String get selectedPeriod => _selectedPeriod;
  DateTimeRange? get customDateRange => _customDateRange;

  String? get _startDateStr {
    return DateHelper.getDateRangeForPreset(_selectedPeriod, customRange: _customDateRange).dateFrom;
  }

  String? get _endDateStr {
    return DateHelper.getDateRangeForPreset(_selectedPeriod, customRange: _customDateRange).dateTo;
  }

  Future<void> fetchDashboard() async {
    _fetchCashSummary();
    // 1. Instant cache retrieval for 0ms UI load on tab re-entry
    final cachedDashboard = _dashboardRepository.getCachedData(
      period: _selectedPeriod,
      startDate: _startDateStr,
      endDate: _endDateStr,
    );
    final cachedProfit = ProfitIntelligenceRepository().cachedSummary;

    if (mounted) {
      setState(() {
        if (cachedDashboard != null) {
          _dashboardData = cachedDashboard;
          _isLoading = false;
          if (_dashboardData!.discountBanner != null &&
              _dashboardData!.discountBanner!['has_discount'] == true &&
              !_hasShownDiscountDialog) {
            _hasShownDiscountDialog = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showDiscountPromotionalDialog(_dashboardData!.discountBanner!);
            });
          }
        } else {
          _isLoading = true;
        }
        if (cachedProfit != null) {
          _profitAiData = cachedProfit;
        }
        _errorMessage = null;
      });
    }

    try {
      // 2. Parallel network calls for minimum loading time
      final results = await Future.wait([
        _dashboardRepository.getDashboardData(
          period: _selectedPeriod,
          startDate: _startDateStr,
          endDate: _endDateStr,
        ),
        ProfitIntelligenceRepository().getSummary().catchError(
          (_) => ApiResponse<ProfitIntelligenceData>(success: false, message: ''),
        ),
        NotificationRepository().fetchNotifications().catchError(
          (_) => <String, dynamic>{'unreadCount': 0},
        ),
        RepairRepository().getRepairs(
          dateFrom: _startDateStr,
          dateTo: _endDateStr,
        ).catchError(
          (_) => ApiResponse<List<Repair>>(success: false, message: ''),
        ),
        PurchaseRepository().getPurchases(
          dateFrom: _startDateStr,
          dateTo: _endDateStr,
        ).catchError(
          (_) => ApiResponse<PurchaseResponse>(success: false, message: ''),
        ),
      ]);

      final res = results[0] as ApiResponse<DashboardData>;
      final profitRes = results[1] as ApiResponse<ProfitIntelligenceData>;
      final notifRes = results[2] as Map<String, dynamic>;
      final repairListRes = results[3] as ApiResponse<List<Repair>>;
      final purchaseRes = results[4] as ApiResponse<PurchaseResponse>;

      if (mounted) {
        setState(() {
          if (profitRes.success && profitRes.data != null) {
            _profitAiData = profitRes.data;
          }
          if (notifRes.containsKey('unreadCount') && notifRes['unreadCount'] is int) {
            _unreadNotifCount = notifRes['unreadCount'] as int;
          }

          if (res.success && res.data != null) {
            var dashData = res.data!;

            double repairEarnedSum = 0.0;
            double repairDueSum = 0.0;
            List<Repair> repairList = [];
            if (repairListRes.success && repairListRes.data != null) {
              repairList = repairListRes.data!;
              for (final r in repairList) {
                repairEarnedSum += r.amountPaid;
                repairDueSum += r.amountDue;
              }
            }

            double purchaseTotalSum = 0.0;
            double purchasePaidSum = 0.0;
            double purchaseDueSum = 0.0;
            int purchaseCount = 0;
            if (purchaseRes.success && purchaseRes.data != null) {
              final pData = purchaseRes.data!;
              purchaseTotalSum = pData.totalAmount;
              purchasePaidSum = pData.totalPaid;
              purchaseDueSum = pData.totalOutstanding;
              purchaseCount = pData.totalCount;

              if (purchaseTotalSum == 0 && pData.purchases.isNotEmpty) {
                for (final p in pData.purchases) {
                  purchaseTotalSum += p.grandTotal;
                  purchasePaidSum += p.amountPaid;
                  purchaseDueSum += p.outstandingAmount;
                }
                purchaseCount = pData.purchases.length;
              }
            }

            double repairPartsCost = dashData.repairs.partsCost;
            double repairTechCost = dashData.repairs.technicianCost;
            double repairProfit = dashData.repairs.netProfit;

            // Only fallback to aggregating from repairList if backend returned zero earnings and zero profit
            if (repairProfit == 0 && dashData.repairs.totalEarnings == 0 && repairList.isNotEmpty) {
              repairPartsCost = 0.0;
              repairTechCost = 0.0;
              for (final r in repairList) {
                repairPartsCost += r.partsCostTotal;
                repairTechCost += r.technicianCost;
                repairProfit += r.netProfit;
              }
            }

            final updatedRepairs = RepairSummary(
              activeRepairsCount: dashData.repairs.activeRepairsCount,
              readyCount: dashData.repairs.readyCount,
              waitingCustomerCount: dashData.repairs.waitingCustomerCount,
              waitingPartsCount: dashData.repairs.waitingPartsCount,
              totalRepairsCount: dashData.repairs.totalRepairsCount > 0
                  ? dashData.repairs.totalRepairsCount
                  : repairList.length,
              totalEarnings: (dashData.repairs.totalEarnings > 0) ? dashData.repairs.totalEarnings : repairEarnedSum,
              totalDue: (dashData.repairs.totalDue > 0) ? dashData.repairs.totalDue : repairDueSum,
              partsCost: repairPartsCost,
              technicianCost: repairTechCost,
              netProfit: repairProfit,
              allTimeActiveCount: dashData.repairs.allTimeActiveCount,
            );

            final updatedPurchases = PurchaseSummary(
              totalPurchases: (dashData.purchases.totalPurchases > 0) ? dashData.purchases.totalPurchases : purchaseTotalSum,
              totalPaid: (dashData.purchases.totalPaid > 0) ? dashData.purchases.totalPaid : purchasePaidSum,
              totalOutstanding: (dashData.purchases.totalOutstanding > 0) ? dashData.purchases.totalOutstanding : purchaseDueSum,
              totalCount: (dashData.purchases.totalCount > 0) ? dashData.purchases.totalCount : purchaseCount,
              allTimeVendorDues: (dashData.purchases.allTimeVendorDues > 0) ? dashData.purchases.allTimeVendorDues : purchaseDueSum,
            );

            final actualRepairProfit = (dashData.financialOverview.repairEarnings > 0)
                ? dashData.financialOverview.repairEarnings
                : repairProfit;

            final actualRepairEarned = (dashData.repairs.totalEarnings > 0)
                ? dashData.repairs.totalEarnings
                : repairEarnedSum;

            final actualPurchases = (dashData.financialOverview.totalPurchases > 0)
                ? dashData.financialOverview.totalPurchases
                : purchaseTotalSum;

            final salesProfitVal = (dashData.sales.netProfit > 0)
                ? dashData.sales.netProfit
                : dashData.financialOverview.salesProfit;
            final repairProfitVal = actualRepairProfit;
            final usedMobileProfitVal = (dashData.usedMobiles.totalProfit > 0)
                ? dashData.usedMobiles.totalProfit
                : dashData.financialOverview.usedMobileProfit;
            final totalProfitVal = salesProfitVal + repairProfitVal + usedMobileProfitVal;

            final updatedFin = FinancialOverview(
              totalSales: dashData.financialOverview.totalSales,
              invoiceSales: dashData.sales.totalSales,
              salesProfit: salesProfitVal,
              usedMobileSales: dashData.usedMobiles.totalSales,
              usedMobileProfit: usedMobileProfitVal,
              repairEarnings: repairProfitVal,
              totalPurchases: actualPurchases,
              totalExpenses: dashData.financialOverview.totalExpenses,
              netProfit: totalProfitVal,
              cashCollected: dashData.financialOverview.cashCollected + actualRepairEarned,
              cashPaidPurchases: purchasePaidSum > 0 ? purchasePaidSum : dashData.financialOverview.cashPaidPurchases,
              cashPaidExpenses: dashData.financialOverview.cashPaidExpenses,
              netCashRemaining: dashData.financialOverview.netCashRemaining + actualRepairEarned - purchasePaidSum,
            );

            // A shop is only truly empty if ALL-TIME data has 0 records and user is viewing all_time
            final bool isEmpty = (_selectedPeriod == 'all_time') &&
                dashData.isEmptyShop &&
                repairList.isEmpty &&
                purchaseTotalSum == 0;

            dashData = DashboardData(
              period: dashData.period,
              startDate: dashData.startDate,
              endDate: dashData.endDate,
              isEmptyShop: isEmpty,
              shopName: dashData.shopName,
              ownerName: dashData.ownerName,
              logoUrl: dashData.logoUrl,
              daysRemaining: dashData.daysRemaining,
              isExpiringSoon: dashData.isExpiringSoon,
              financialOverview: updatedFin,
              sales: dashData.sales,
              purchases: updatedPurchases,
              repairs: updatedRepairs,
              inventory: dashData.inventory,
              expenses: dashData.expenses,
              usedMobiles: dashData.usedMobiles,
              attention: dashData.attention,
              paymentReminders: dashData.paymentReminders,
              recentActivity: dashData.recentActivity,
              discountBanner: dashData.discountBanner,
            );

            _dashboardData = dashData;
            _isLoading = false;
            _errorMessage = null;

            if (_dashboardData != null) {
              if (_dashboardData!.discountBanner != null &&
                  _dashboardData!.discountBanner!['has_discount'] == true &&
                  !_hasShownDiscountDialog) {
                _hasShownDiscountDialog = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _showDiscountPromotionalDialog(_dashboardData!.discountBanner!);
                });
              } else if ((_dashboardData!.daysRemaining <= 10 || _dashboardData!.isExpiringSoon) &&
                  !_hasShownExpiryDialog) {
                _hasShownExpiryDialog = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _showSubscriptionExpiryDialog(_dashboardData!.daysRemaining);
                });
              }
            }
          } else {
            if (_dashboardData == null) {
              _errorMessage = AppErrorMapper.mapMessage(res.message);
            }
            _isLoading = false;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_dashboardData == null) {
            _errorMessage = AppErrorMapper.mapMessage(e.toString());
          }
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    final String shopName = (_dashboardData?.shopName != null &&
            _dashboardData!.shopName.isNotEmpty &&
            _dashboardData!.shopName != 'Mobile Repair Shop')
        ? _dashboardData!.shopName
        : (_storedShopName.isNotEmpty ? _storedShopName : 'Mobile Repair Shop');

    final String ownerName = (_dashboardData?.ownerName != null &&
            _dashboardData!.ownerName.isNotEmpty &&
            _dashboardData!.ownerName != 'Shop Owner')
        ? _dashboardData!.ownerName
        : (_storedOwnerName.isNotEmpty ? _storedOwnerName : 'Shop Owner');

    final bool isSearchActive = _isTopSearchVisible || _isSearchingDirectly || _topSearchController.text.isNotEmpty;

    return PopScope(
      canPop: !isSearchActive,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (isSearchActive) {
          _closeTopSearchBar();
        }
      },
      child: Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(shopName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('Welcome back, $ownerName', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
        backgroundColor: AppColors.primary,
        elevation: 0,
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined, color: Colors.white),
                tooltip: 'Notifications',
                onPressed: () async {
                  await NotificationsScreen.show(context);
                  _fetchUnreadNotificationCount();
                },
              ),
              if (_unreadNotifCount > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primary, width: 1.5),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      _unreadNotifCount > 99 ? '99+' : '$_unreadNotifCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          const ProfitVisibilityToggle(),
          IconButton(
            icon: Icon(
              _isTopSearchVisible ? Icons.search_off_rounded : Icons.search_rounded,
              color: Colors.white,
            ),
            tooltip: _isTopSearchVisible ? 'Close Search' : 'Search Device, IMEI, Customer',
            onPressed: _toggleTopSearch,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: fetchDashboard,
          ),
        ],
      ),
      drawer: DashboardDrawer(
        shopName: shopName,
        ownerName: ownerName,
        logoUrl: _dashboardData?.logoUrl ?? _storedShopLogoUrl,
        onTabSelected: widget.onTabSelected,
        isReferralEnabled: _isReferralEnabled,
        referralPoints: _referralPoints,
        onReferralReturned: _loadReferralStatus,
      ),
      body: Column(
        children: [
          // Pinned Top Search Bar: Device, IMEI, Customer Name & Mobile Search (Default Hidden / Collapsed)
          if (_isTopSearchVisible) _buildTopSearchBar(),

          // Body Content: Live search results when searching, otherwise normal dashboard
          Expanded(
            child: (_isTopSearchVisible && _isSearchingDirectly)
                ? _buildDirectSearchResultsView()
                : RefreshIndicator(
                    onRefresh: fetchDashboard,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Period Filter Header Bar
                          _buildPeriodFilterBar(),

              // Compact Once-a-Day Visiting Card & Map Notice Strip
              if (_showVisitingCardBanner)
                _buildVisitingCardNoticeStrip(isDark),

              if (_isLoading)
                AppShimmer.detailsLoading()
              else if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Center(
                    child: Column(
                      children: [
                        Text(_errorMessage!, style: const TextStyle(color: AppColors.error)),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: fetchDashboard, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              else if (_dashboardData != null) ...[
                if (_dashboardData!.discountBanner != null &&
                    _dashboardData!.discountBanner!['has_discount'] == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _buildDiscountBanner(_dashboardData!.discountBanner!),
                  ),
                if (_dashboardData!.isEmptyShop && _selectedPeriod == 'all_time')
                  _buildEmptyShopOnboarding()
                else ...[
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Subscription Expiry Highlight Card
                        if (_dashboardData!.daysRemaining <= 10 || _dashboardData!.isExpiringSoon)
                          _buildSubscriptionHighlightCard(_dashboardData!.daysRemaining),

                        // Helpful Notice When Selected Period Has No Records Yet
                        if (!_hasPeriodRecords)
                          _buildNoPeriodRecordsBanner(),

                        // Payment Due Reminders Alert (1 day prior, due today, overdue)
                        PaymentRemindersBanner(
                          reminders: _dashboardData!.paymentReminders,
                          onUpdated: fetchDashboard,
                        ),

                        // 0. Today's Cash & Money Register Quick Banner
                        if (_hasCashRegisterAccess) ...[
                          _buildCashRegisterTopCard(),
                          const SizedBox(height: 14),
                        ],

                        // 1. Financial Overview & Net Profit Card
                        _buildFinancialSummaryCard(_dashboardData!.financialOverview),
                        const SizedBox(height: 20),

                        // 2. Shop Performance Metrics Summary (Repairs, Sales, Purchases, Inventory, Expenses)
                        Text('Shop Performance Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor, letterSpacing: -0.3)),
                        const SizedBox(height: 10),
                        _buildRepairSummaryCard(_dashboardData!.repairs),
                        const SizedBox(height: 12),
                        _buildSalesSummaryCard(_dashboardData!.sales),
                        const SizedBox(height: 12),
                        _buildUsedMobileSummaryCard(_dashboardData!.usedMobiles),
                        const SizedBox(height: 12),
                        _buildPurchaseSummaryCard(_dashboardData!.purchases),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: _buildInventorySummaryCard(_dashboardData!.inventory)),
                            const SizedBox(width: 12),
                            Expanded(child: _buildExpenseSummaryCard(_dashboardData!.expenses)),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // 3. Fast Creation Actions Section (Quick Daily Tasks)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor, letterSpacing: -0.3)),
                            Text('Tap to create', style: TextStyle(fontSize: 11, color: textMutedColor)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildFastActionsGrid(),
                        const SizedBox(height: 20),

                        // 4. Profit AI Business Assistant Banner
                        _buildTopProfitAiBanner(),
                        const SizedBox(height: 24),

                        // 5. Organized Business Management Modules
                        Text('Business Management Modules', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor, letterSpacing: -0.3)),
                        const SizedBox(height: 4),
                        Text('Select a module to manage records, invoices, stock & customers.', style: TextStyle(fontSize: 11.5, color: textMutedColor)),
                        const SizedBox(height: 12),
                        _buildStructuredModulesList(),
                        const SizedBox(height: 20),

                        // 6. Needs Attention Section
                        if (_dashboardData!.attention.isNotEmpty) ...[
                          Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
                              const SizedBox(width: 6),
                              Text('Needs Attention', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: textColor, letterSpacing: -0.3)),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.warning.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                                child: Text('${_dashboardData!.attention.length} items', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.warning)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ..._dashboardData!.attention.map((item) => _buildAttentionCard(item)),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    ),
          ],
        ),
      ),
    );
  }



  // Compact Once-a-Day Visiting Card & Shop Map Announcement Strip
  Widget _buildVisitingCardNoticeStrip(bool isDark) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 2),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1B4B).withOpacity(0.4) : const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF6366F1).withOpacity(0.35) : const Color(0xFFC7D2FE),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _openVisitingCardFromBanner,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                // Small gradient icon badge
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.badge_rounded, color: Colors.white, size: 16),
                ),
                const SizedBox(width: 9),

                // Main Notice Text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Free Digital Visiting Card & Map',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? const Color(0xFFE0E7FF) : const Color(0xFF312E81),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '1-Tap GPS map, UPI QR & 5 styles • Share on WhatsApp',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 4),

                // Tap arrow
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: Color(0xFF6366F1),
                ),
                const SizedBox(width: 4),

                // Close / Cross icon to dismiss
                InkWell(
                  onTap: _dismissVisitingCardBanner,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // TOP USP BANNER: Profit AI Business Assistant
  Widget _buildTopProfitAiBanner() {
    final healthScore = _profitAiData?.health.score ?? 85;
    final rating = _profitAiData?.health.rating ?? 'Good';
    final extraProfit = _profitAiData?.potentialExtraProfit ?? 0.0;
    final extraProfitFormatted = _profitAiData?.potentialExtraProfitFormatted ?? 'Analyze your shop profit leaks in real time.';

    Color ratingBgColor = healthScore >= 80 ? AppColors.accent : (healthScore >= 60 ? AppColors.warning : AppColors.error);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFA7F3D0), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withOpacity(0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: Color(0xFF047857), size: 20),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'PROFIT AI ASSISTANT',
                              style: TextStyle(
                                color: Color(0xFF047857),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: 0.8,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: ratingBgColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.favorite_rounded, color: Colors.white, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Health: $healthScore/100 ($rating)',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  extraProfit > 0 ? extraProfitFormatted : 'Real-time AI Business Analysis & Profit Recovery',
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w800, height: 1.3),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Automated analysis checks underpriced repairs, slow stock, warranty loss & unpaid dues.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.35),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () => NavUtils.pushNamed(context, AppRoutes.profitIntelligence),
            borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
              decoration: const BoxDecoration(
                gradient: AppColors.profitGradient,
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Open Profit AI Analysis',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopSearchBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: AppColors.primary,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Search Text Field Bar
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _topSearchController,
              focusNode: _topSearchFocusNode,
              onChanged: _onTopSearchChanged,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => _performTopSearch(val.trim()),
              enableInteractiveSelection: true,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: 'Search Device, IMEI, Customer, Mobile...',
                hintStyle: TextStyle(
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                  fontSize: 12.5,
                ),
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 22),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_topSearchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear_rounded, color: Colors.grey, size: 19),
                        tooltip: 'Clear search',
                        onPressed: _clearTopSearch,
                      ),
                    IconButton(
                      icon: const Icon(Icons.content_paste_rounded, color: AppColors.primary, size: 19),
                      tooltip: 'Paste from clipboard',
                      onPressed: _pasteFromClipboard,
                    ),
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary, size: 19),
                      tooltip: 'Scan IMEI or Barcode',
                      onPressed: _scanTopSearchBarcode,
                    ),
                    Container(
                      height: 18,
                      width: 1,
                      color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.grey, size: 20),
                      tooltip: 'Close search bar',
                      onPressed: _closeTopSearchBar,
                    ),
                  ],
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),

          // 2. Category Filter Tabs (Priority: Repairs & Sales first)
          if (_isSearchingDirectly) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildSearchFilterTabChip('all', 'All (${_searchedRepairs.length + _searchedSales.length + _searchedCustomersTotal + _searchedDevices.length})'),
                  const SizedBox(width: 6),
                  _buildSearchFilterTabChip('repairs', '🔧 Repairs (${_searchedRepairs.length})'),
                  const SizedBox(width: 6),
                  _buildSearchFilterTabChip('sales', '🛍️ Sales (${_searchedSales.length})'),
                  const SizedBox(width: 6),
                  _buildSearchFilterTabChip('customers', '👤 Customers ($_searchedCustomersTotal)'),
                  const SizedBox(width: 6),
                  _buildSearchFilterTabChip('devices', '📱 Devices (${_searchedDevices.length})'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchFilterTabChip(String tabKey, String label) {
    final isSelected = _searchFilterTab == tabKey;
    return InkWell(
      onTap: () => setState(() => _searchFilterTab = tabKey),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white.withOpacity(0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.white : Colors.white.withOpacity(0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.primary : Colors.white,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildDirectSearchResultsView() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isSearchLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 16),
              Text(
                'Searching repairs, sales, customers, and devices for "${_topSearchController.text}"...',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 40),
              const SizedBox(height: 12),
              Text(_searchError!, style: const TextStyle(color: AppColors.error), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => _performTopSearch(_topSearchController.text.trim()),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry Search'),
              ),
            ],
          ),
        ),
      );
    }

    final totalCount = _searchedRepairs.length + _searchedSales.length + _searchedCustomersTotal + _searchedDevices.length;
    final query = _topSearchController.text.trim();
    const int maxPreview = 5;

    if (totalCount == 0) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.search_off_rounded, size: 48, color: AppColors.primary.withOpacity(0.7)),
              ),
              const SizedBox(height: 16),
              Text(
                'No Results for "${_topSearchController.text}"',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'No matching repairs, sales, customers, or devices found.\nTry searching with a partial name or digits.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _closeTopSearchBar,
                icon: const Icon(Icons.clear_rounded, size: 16),
                label: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      );
    }

    void openRepairsListing() {
      Navigator.pushNamed(context, AppRoutes.repairs, arguments: {'search': query, 'period': 'all_time'});
    }

    void openSalesListing() {
      Navigator.pushNamed(context, AppRoutes.sales, arguments: {'search': query, 'period': 'all_time'});
    }

    void openCustomersListing() {
      Navigator.pushNamed(context, AppRoutes.customers, arguments: {'search': query});
    }

    void openDevicesListing() {
      Navigator.pushNamed(context, AppRoutes.deviceSearch, arguments: {'search': query});
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // Summary Header Bar
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.06) : Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isDark ? Colors.white12 : Colors.blue.shade100),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Found $totalCount match(es) • Recent first',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.primary),
              ),
              InkWell(
                onTap: _closeTopSearchBar,
                child: const Text('Back to Dashboard', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
              ),
            ],
          ),
        ),

        // 1. PRIORITY: Repair Job Cards
        if ((_searchFilterTab == 'all' || _searchFilterTab == 'repairs') && _searchedRepairs.isNotEmpty) ...[
          _buildSearchSectionHeader('🔧 Repair Job Cards', _searchedRepairs.length, onBrowseAll: openRepairsListing),
          const SizedBox(height: 8),
          ..._searchedRepairs.take(maxPreview).map(_buildSearchedRepairCard),
          if (_searchedRepairs.length > maxPreview)
            _buildViewAllSectionButton('View all ${_searchedRepairs.length} Repairs in Listing', openRepairsListing),
          const SizedBox(height: 14),
        ],

        // 2. PRIORITY: Sales & Invoices
        if ((_searchFilterTab == 'all' || _searchFilterTab == 'sales') && _searchedSales.isNotEmpty) ...[
          _buildSearchSectionHeader('🛍️ Sales & Invoices', _searchedSales.length, onBrowseAll: openSalesListing),
          const SizedBox(height: 8),
          ..._searchedSales.take(maxPreview).map(_buildSearchedSaleCard),
          if (_searchedSales.length > maxPreview)
            _buildViewAllSectionButton('View all ${_searchedSales.length} Sales in Listing', openSalesListing),
          const SizedBox(height: 14),
        ],

        // 3. Customers
        if ((_searchFilterTab == 'all' || _searchFilterTab == 'customers') && _searchedCustomers.isNotEmpty) ...[
          _buildSearchSectionHeader('👤 Customers & Phone Numbers', _searchedCustomersTotal, onBrowseAll: openCustomersListing),
          const SizedBox(height: 8),
          ..._searchedCustomers.take(maxPreview).map(_buildSearchedCustomerCard),
          if (_searchedCustomersTotal > maxPreview)
            _buildViewAllSectionButton('View all $_searchedCustomersTotal Customers in Listing', openCustomersListing),
          const SizedBox(height: 14),
        ],

        // 4. Devices
        if ((_searchFilterTab == 'all' || _searchFilterTab == 'devices') && _searchedDevices.isNotEmpty) ...[
          _buildSearchSectionHeader('📱 Registered Devices & IMEIs', _searchedDevices.length, onBrowseAll: openDevicesListing),
          const SizedBox(height: 8),
          ..._searchedDevices.take(maxPreview).map(_buildSearchedDeviceCard),
          if (_searchedDevices.length > maxPreview)
            _buildViewAllSectionButton('View all ${_searchedDevices.length} Devices in Listing', openDevicesListing),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildViewAllSectionButton(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.open_in_new_rounded, size: 15),
          label: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: BorderSide(color: AppColors.primary.withOpacity(0.35)),
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchSectionHeader(String title, int count, {VoidCallback? onBrowseAll}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '$title ($count)',
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
        if (onBrowseAll != null)
          InkWell(
            onTap: onBrowseAll,
            child: const Text(
              'Browse all →',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchedDeviceCard(Device device) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final customer = device.customer;
    final hasImei1 = device.imei1 != null && device.imei1!.trim().isNotEmpty;
    final hasImei2 = device.imei2 != null && device.imei2!.trim().isNotEmpty;
    final hasSerial = device.serialNumber != null && device.serialNumber!.trim().isNotEmpty;
    final dateStr = DateHelper.formatDate(device.purchaseDate ?? device.createdAt);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CustomCard(
        padding: const EdgeInsets.all(14),
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.deviceDetails, arguments: device);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(_getDeviceIcon(device.deviceType), color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${device.brand} ${device.model}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateStr.isNotEmpty ? '${device.deviceType} • $dateStr' : device.deviceType,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
              ],
            ),
            if (hasImei1 || hasImei2 || hasSerial) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (hasImei1)
                    InkWell(
                      onTap: () => _copyToClipboard(device.imei1!, 'IMEI 1'),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.copy_rounded, size: 11, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text('IMEI 1: ${device.imei1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                          ],
                        ),
                      ),
                    ),
                  if (hasImei2)
                    InkWell(
                      onTap: () => _copyToClipboard(device.imei2!, 'IMEI 2'),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.copy_rounded, size: 11, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text('IMEI 2: ${device.imei2}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                          ],
                        ),
                      ),
                    ),
                  if (hasSerial)
                    InkWell(
                      onTap: () => _copyToClipboard(device.serialNumber!, 'Serial Number'),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.indigo.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.copy_rounded, size: 11, color: Colors.indigo),
                            const SizedBox(width: 4),
                            Text('SN: ${device.serialNumber}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.indigo)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (customer != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.05) : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline_rounded, size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${customer.name} (${customer.mobile})',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (customer.mobile.isNotEmpty) ...[
                      IconButton(
                        icon: const Icon(Icons.phone_rounded, size: 16, color: Colors.green),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Call Customer',
                        onPressed: () => _makeCall(customer.mobile),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        icon: const WhatsAppIcon(size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'WhatsApp',
                        onPressed: () => WhatsAppHelper.openChat(context, phone: customer.mobile),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchedCustomerCard(Customer customer) {
    final dateStr = DateHelper.formatDate(customer.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CustomCard(
        padding: const EdgeInsets.all(14),
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.customerDetails, arguments: customer);
        },
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppColors.primary.withOpacity(0.12),
              foregroundColor: AppColors.primary,
              radius: 20,
              child: Text(
                customer.name.isNotEmpty ? customer.name[0].toUpperCase() : 'C',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          customer.name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (customer.totalDue > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Due: ₹${customer.totalDue.toStringAsFixed(0)}',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.phone_rounded, size: 12, color: AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Text(
                            customer.mobile,
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                      if (dateStr.isNotEmpty)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today_rounded, size: 11, color: AppColors.textMuted),
                            const SizedBox(width: 3),
                            Text(dateStr, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          ],
                        ),
                    ],
                  ),
                  if (customer.city != null && customer.city!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      customer.city!,
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            if (customer.mobile.isNotEmpty) ...[
              IconButton(
                icon: const Icon(Icons.phone_rounded, size: 18, color: Colors.green),
                tooltip: 'Call',
                onPressed: () => _makeCall(customer.mobile),
              ),
              IconButton(
                icon: const WhatsAppIcon(size: 18),
                tooltip: 'WhatsApp',
                onPressed: () => WhatsAppHelper.showCustomerWhatsAppOptions(context, customer),
              ),
            ],
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchedSaleCard(Sale sale) {
    final isPaid = sale.paymentStatus == 'paid';
    final isPartial = sale.paymentStatus == 'partially_paid';
    final statusColor = isPaid
        ? Colors.green.shade700
        : (isPartial ? Colors.orange.shade800 : Colors.red.shade700);
    final statusLabel = isPaid ? 'PAID' : (isPartial ? 'PARTIAL' : 'DUE');
    final dateStr = DateHelper.formatDate(sale.saleDate.isNotEmpty ? sale.saleDate : sale.createdAt);
    final customerName = sale.customerName?.trim().isNotEmpty == true
        ? sale.customerName!
        : (sale.customer?.name ?? 'Walk-in Customer');
    final customerMobile = sale.customerMobile?.trim().isNotEmpty == true
        ? sale.customerMobile!
        : (sale.customer?.mobile ?? '');
    final itemsSummary = sale.items.isNotEmpty
        ? sale.items.map((e) => '${e.productName}${e.quantity > 1 ? ' x${e.quantity}' : ''}').join(', ')
        : '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CustomCard(
        padding: const EdgeInsets.all(14),
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.saleDetails, arguments: sale);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#${sale.invoiceNumber}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal.shade800),
                      ),
                    ),
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.calendar_today_rounded, size: 11, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(dateStr, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                    ],
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              customerMobile.isNotEmpty ? '$customerName ($customerMobile)' : customerName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            if (itemsSummary.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                itemsSummary,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total: ₹${sale.grandTotal.toStringAsFixed(0)}${sale.amountDue > 0 ? ' (Due: ₹${sale.amountDue.toStringAsFixed(0)})' : ''}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: sale.amountDue > 0 ? AppColors.error : AppColors.success,
                  ),
                ),
                Row(
                  children: [
                    if (customerMobile.isNotEmpty)
                      IconButton(
                        icon: const WhatsAppIcon(size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'WhatsApp Invoice',
                        onPressed: () => WhatsAppHelper.showWhatsAppSalePromptDialog(context, sale),
                      ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppColors.textMuted),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchedRepairCard(Repair repair) {
    final statusColor = _getRepairStatusColor(repair.repairStatus);
    final totalCost = repair.finalCost > 0 ? repair.finalCost : repair.estimatedCost;
    final dateStr = DateHelper.formatDate(repair.dateReceived.isNotEmpty ? repair.dateReceived : repair.createdAt);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CustomCard(
        padding: const EdgeInsets.all(14),
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.repairDetails, arguments: repair);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#${repair.jobNumber}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                      ),
                    ),
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.calendar_today_rounded, size: 11, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        dateStr,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    repair.repairStatus.toUpperCase(),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5, color: statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${repair.device?.brand ?? ''} ${repair.device?.model ?? 'Device'}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            if ((repair.device?.imei1 != null && repair.device!.imei1!.trim().isNotEmpty) ||
                (repair.device?.imei2 != null && repair.device!.imei2!.trim().isNotEmpty) ||
                (repair.device?.serialNumber != null && repair.device!.serialNumber!.trim().isNotEmpty)) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.qr_code_2_rounded, size: 13, color: Colors.blueGrey.shade600),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      [
                        if (repair.device?.imei1 != null && repair.device!.imei1!.trim().isNotEmpty)
                          'IMEI 1: ${repair.device!.imei1}',
                        if (repair.device?.imei2 != null && repair.device!.imei2!.trim().isNotEmpty)
                          'IMEI 2: ${repair.device!.imei2}',
                        if (repair.device?.serialNumber != null && repair.device!.serialNumber!.trim().isNotEmpty)
                          'SN: ${repair.device!.serialNumber}',
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.blueGrey.shade700,
                        fontFamily: 'monospace',
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 2),
            Text(
              'Customer: ${repair.customer?.name ?? 'Unknown'} (${repair.customer?.mobile ?? ''})',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (repair.problemDescription.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Issue: ${repair.problemDescription}',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total: \u20B9${totalCost.toStringAsFixed(0)} ${repair.amountDue > 0 ? '(Due: \u20B9${repair.amountDue.toStringAsFixed(0)})' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: repair.amountDue > 0 ? AppColors.error : AppColors.success,
                  ),
                ),
                Row(
                  children: [
                    if (repair.customer?.mobile != null && repair.customer!.mobile.isNotEmpty)
                      IconButton(
                        icon: const WhatsAppIcon(size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'WhatsApp update',
                        onPressed: () => WhatsAppHelper.showRepairWhatsAppOptions(context, repair),
                      ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppColors.textMuted),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodFilterBar() {
    return Container(
      color: AppColors.primary,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildPeriodChip('Today', 'today'),
            const SizedBox(width: 8),
            _buildPeriodChip('This Month', 'this_month'),
            const SizedBox(width: 8),
            _buildPeriodChip('Last Month', 'last_month'),
            const SizedBox(width: 8),
            _buildPeriodChip('This Year', 'this_year'),
            const SizedBox(width: 8),
            InkWell(
              onTap: _pickCustomDateRange,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: _selectedPeriod == 'custom' ? Colors.white : Colors.white24,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      size: 14,
                      color: _selectedPeriod == 'custom' ? AppColors.primary : Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _selectedPeriod == 'custom' && _customDateRange != null
                          ? '${_customDateRange!.start.day}/${_customDateRange!.start.month} - ${_customDateRange!.end.day}/${_customDateRange!.end.month}'
                          : 'Custom Date',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _selectedPeriod == 'custom' ? FontWeight.w800 : FontWeight.w600,
                        color: _selectedPeriod == 'custom' ? AppColors.primary : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodChip(String label, String value) {
    final isSelected = _selectedPeriod == value;
    return InkWell(
      onTap: () => _onPeriodSelected(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white24,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected ? AppColors.primary : Colors.white,
          ),
        ),
      ),
    );
  }

  void _showFirstOpenReferralDialog() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Gradient Top Header with Close (X) Icon
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: InkWell(
                      onTap: () => Navigator.pop(ctx),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 42),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Refer & Earn Rewards!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Invite other mobile shops & save on your plan recharges',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            // Highlighted Details Body
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_referralRewardMode != 'recharge_only' && _referralSignupPoints > 0) ...[
                    _buildPopupHighlightRow(
                      icon: Icons.person_add_alt_1_rounded,
                      iconColor: const Color(0xFF059669),
                      title: 'Instant Signup Reward',
                      subtitle:
                          'Earn ${_referralSignupPoints.toStringAsFixed(0)} Points (₹${_referralSignupPoints.toStringAsFixed(0)}) when a shop registers with your code.',
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_referralRechargePercent > 0) ...[
                    _buildPopupHighlightRow(
                      icon: Icons.autorenew_rounded,
                      iconColor: const Color(0xFF4F46E5),
                      title: '${_referralRechargePercent.toStringAsFixed(0)}% Recharge Commission',
                      subtitle:
                          'Earn ${_referralRechargePercent.toStringAsFixed(0)}% of every paid plan recharge made by your referred shops.',
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildPopupHighlightRow(
                    icon: Icons.account_balance_wallet_rounded,
                    iconColor: const Color(0xFFD97706),
                    title: 'Redeem Up to ${_referralMaxRedeemPercent.toStringAsFixed(0)}% on Plans',
                    subtitle: '1 Point = ₹1 discount on your own subscription plan recharge.',
                  ),
                  if (_referralWelcomePoints > 0) ...[
                    const SizedBox(height: 12),
                    _buildPopupHighlightRow(
                      icon: Icons.celebration_rounded,
                      iconColor: const Color(0xFF7C3AED),
                      title: 'Friend Welcome Bonus',
                      subtitle:
                          'Your referred shop also gets ${_referralWelcomePoints.toStringAsFixed(0)} bonus points on signup!',
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openReferAndEarn();
                      },
                      icon: const Icon(Icons.share_rounded, size: 19),
                      label: const Text(
                        'Open Refer & Earn Now',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4F46E5),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 2,
                      ),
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

  Widget _buildPopupHighlightRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: iconColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: iconColor.withOpacity(0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: iconColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade800,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionHighlightCard(int daysRemaining) {
    final isExpired = daysRemaining <= 0;
    final hasPoints = _referralPoints > 0;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isExpired ? Colors.red.shade50 : Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isExpired ? Colors.red.shade200 : Colors.amber.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isExpired ? Icons.warning_rounded : Icons.timer_outlined,
                color: isExpired ? AppColors.error : AppColors.warning,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isExpired ? 'Subscription Expired' : 'Plan Expiring Soon ($daysRemaining Days Left)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isExpired ? AppColors.error : Colors.amber.shade900,
                      ),
                    ),
                    Text(
                      isExpired ? 'Renew now to maintain full access' : 'Renew plan now to prevent feature restriction',
                      style: TextStyle(fontSize: 11, color: isExpired ? Colors.red.shade800 : Colors.amber.shade800),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isExpired ? AppColors.error : AppColors.warning,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  elevation: 0,
                ),
                onPressed: () => NavUtils.pushNamed(context, AppRoutes.subscription),
                child: Text(
                  hasPoints ? 'Use Pts & Renew' : 'Renew',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (hasPoints) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => NavUtils.pushNamed(context, AppRoutes.subscription),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have ${_referralPoints.toStringAsFixed(2)} pts (₹${_referralPoints.toStringAsFixed(2)}) — Use points & save on renewal!',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 12),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool get _hasPeriodRecords {
    if (_dashboardData == null) return true;
    final fin = _dashboardData!.financialOverview;
    final rep = _dashboardData!.repairs;
    final sal = _dashboardData!.sales;
    final pur = _dashboardData!.purchases;
    return fin.totalSales > 0 ||
        fin.repairEarnings > 0 ||
        fin.totalPurchases > 0 ||
        fin.totalExpenses > 0 ||
        rep.totalRepairsCount > 0 ||
        rep.activeRepairsCount > 0 ||
        sal.totalCount > 0 ||
        pur.totalCount > 0;
  }

  String get _selectedPeriodDisplayName {
    switch (_selectedPeriod) {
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
          return '${_customDateRange!.start.day}/${_customDateRange!.start.month} - ${_customDateRange!.end.day}/${_customDateRange!.end.month}';
        }
        return 'Selected Dates';
      case 'all_time':
      default:
        return 'All Time';
    }
  }

  Widget _buildCashRegisterTopCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = _cashSummary;
    final cashAmt = cs != null
        ? (cs.isClosed ? (cs.session?.actualClosingCash ?? cs.expectedCash) : cs.expectedCash)
        : 0.0;
    final onlineAmt = cs?.netOnline ?? 0.0;

    return InkWell(
      onTap: () async {
        await NavUtils.pushNamed(context, AppRoutes.cashRegister);
        _fetchCashSummary();
      },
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
                  Row(
                    children: [
                      Text(
                        "Today's Cash Register",
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  cs != null
                      ? Row(
                          children: [
                            Text(
                              'Cash: ₹${cashAmt.toStringAsFixed(0)}',
                              style: const TextStyle(color: AppColors.primary, fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '  •  ',
                              style: TextStyle(color: isDark ? Colors.grey.shade500 : Colors.grey.shade400),
                            ),
                            Text(
                              'Online: ₹${onlineAmt.toStringAsFixed(0)}',
                              style: TextStyle(color: Colors.blue.shade700, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        )
                      : const Text(
                          'Tap to open daily cash & online register',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.primary, size: 15),
          ],
        ),
      ),
    );
  }

  Widget _buildNoPeriodRecordsBanner() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? const Color(0xFF3B82F6) : const Color(0xFFBFDBFE), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No Records for $_selectedPeriodDisplayName',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.blue.shade300 : const Color(0xFF1E40AF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'You haven\'t added any repair jobs, sales, or expenses in $_selectedPeriodDisplayName yet. If you want to see your previous records, switch to Last Month or All Time.',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.blue.shade100 : const Color(0xFF1E3A8A),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_selectedPeriod != 'last_month')
                InkWell(
                  onTap: () => _onPeriodSelected('last_month'),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 5),
                        Text(
                          'Switch to Last Month',
                          style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_selectedPeriod != 'all_time')
                InkWell(
                  onTap: () => _onPeriodSelected('all_time'),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isDark ? const Color(0xFF475569) : const Color(0xFF93C5FD)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.all_inclusive_rounded, size: 14, color: isDark ? Colors.white : const Color(0xFF2563EB)),
                        const SizedBox(width: 5),
                        Text(
                          'View All Time',
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF2563EB),
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyShopOnboarding() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                const Icon(Icons.rocket_launch_rounded, size: 44, color: Colors.white),
                const SizedBox(height: 10),
                const Text(
                  'Welcome to Mobile Shop Profit!',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'Your dashboard is live! Add your first repair job, accessory sale, or inventory stock to start tracking profit, customer dues & AI insights.',
                  style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.9), height: 1.35),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Quick Start - Choose an Action',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textColor),
            ),
          ),
          const SizedBox(height: 12),
          _buildOnboardingStepTile(
            number: '1',
            title: 'Add First Repair Job',
            desc: 'Register customer devices for screen, battery, or board repair.',
            icon: Icons.build_rounded,
            onTap: () => NavUtils.pushNamed(context, AppRoutes.createRepair),
          ),
          const SizedBox(height: 12),
          _buildOnboardingStepTile(
            number: '2',
            title: 'Quick Accessory Sale',
            desc: 'Sell tempered glass, covers, or chargers in seconds.',
            icon: Icons.flash_on_rounded,
            onTap: () => _navigateToTab(2, AppRoutes.quickSale),
          ),
          const SizedBox(height: 12),
          _buildOnboardingStepTile(
            number: '3',
            title: 'Add Inventory Stock',
            desc: 'Add products, spare parts, and stock quantities.',
            icon: Icons.inventory_2_rounded,
            onTap: () => NavUtils.pushNamed(context, AppRoutes.addInventoryItem),
          ),
        ],
      ),
    );
  }

  Widget _buildOnboardingStepTile({
    required String number,
    required String title,
    required String desc,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return CustomCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primary.withOpacity(0.12),
            child: Text(number, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
        ],
      ),
    );
  }

  Widget _buildFinancialSummaryCard(FinancialOverview fin) {
    final isProfit = fin.netProfit >= 0;

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfitLedgerScreen(
              initialPeriod: _selectedPeriod,
              initialDateRange: _customDateRange,
              shopName: _dashboardData?.shopName ?? 'Mobile Repair Shop',
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: isProfit
              ? const LinearGradient(
                  colors: [Color(0xFF0D9488), Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : const LinearGradient(
                  colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: (isProfit ? const Color(0xFF059669) : AppColors.error).withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Net Profit & Financial Overview',
                          style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const ProfitVisibilityToggle(color: Colors.white, size: 20),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isProfit ? 'PROFIT' : 'LOSS',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Total Net Profit (Repairs + Sales + Used Mobiles)',
              style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 11.5),
            ),
            const SizedBox(height: 2),
            ProfitText(
              amount: fin.netProfit,
              prefix: '₹',
              decimals: 2,
              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Repair Profit', style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        ProfitText(
                          amount: fin.repairEarnings,
                          prefix: '₹',
                          decimals: 0,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sales Profit', style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        ProfitText(
                          amount: fin.salesProfit,
                          prefix: '₹',
                          decimals: 0,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Used Mob. Profit', style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        ProfitText(
                          amount: fin.usedMobileProfit,
                          prefix: '₹',
                          decimals: 0,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'Tap to view ledger & download PDF / Excel \u2192',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.95),
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsedMobileSummaryCard(UsedMobileSummary usedMobiles) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return CustomCard(
      onTap: () => NavUtils.pushNamed(context, AppRoutes.usedMobiles),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.phone_android_rounded, color: Color(0xFF0284C7), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Used Mobiles & Profit',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => NavUtils.pushNamed(context, AppRoutes.usedMobiles),
                child: const Text('View All \u2192', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sales Revenue (${usedMobiles.soldCount} Sold)', style: TextStyle(fontSize: 11, color: textMutedColor)),
                    const SizedBox(height: 4),
                    Text(
                      '\u20B9${usedMobiles.totalSales.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF0284C7)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Total Profit', style: TextStyle(fontSize: 11, color: textMutedColor)),
                        ValueListenableBuilder<bool>(
                          valueListenable: ProfitVisibilityService().isHiddenNotifier,
                          builder: (context, isHidden, _) {
                            if (isHidden || usedMobiles.profitMargin <= 0) return const SizedBox.shrink();
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    '${usedMobiles.profitMargin.toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProfitText(
                      amount: usedMobiles.totalProfit,
                      prefix: '₹',
                      showSign: true,
                      decimals: 0,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isDark ? AppColors.darkBorder : const Color(0xFFBAE6FD)),
            ),
            child: Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 16, color: Color(0xFF0284C7)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'In-Stock: ${usedMobiles.inStockCount} Phones',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0369A1)),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: ProfitVisibilityService().isHiddenNotifier,
                  builder: (context, _, __) {
                    return Text(
                      'Inv: ${ProfitVisibilityService().format(usedMobiles.inStockInvestment, decimals: 0)}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? AppColors.darkTextSecondary : const Color(0xFF0284C7)),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalesSummaryCard(SalesSummary sales) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return CustomCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.point_of_sale_rounded, color: AppColors.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Sales & Revenue', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _navigateToTab(3, AppRoutes.sales),
                child: const Text('View All \u2192', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sales Revenue', style: TextStyle(fontSize: 11, color: textMutedColor)),
                    const SizedBox(height: 4),
                    Text('\u20B9${sales.totalSales.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Sales Profit', style: TextStyle(fontSize: 11, color: textMutedColor)),
                        ValueListenableBuilder<bool>(
                          valueListenable: ProfitVisibilityService().isHiddenNotifier,
                          builder: (context, isHidden, _) {
                            if (isHidden || sales.profitMargin <= 0) return const SizedBox.shrink();
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    '${sales.profitMargin.toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProfitText(
                      amount: sales.netProfit,
                      prefix: '₹',
                      showSign: true,
                      decimals: 0,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isDark ? AppColors.darkBorder : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline_rounded, size: 16, color: AppColors.accent),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Collected', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('\u20B9${sales.totalCollected.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.accent), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 24, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 6),
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.shopping_bag_outlined, size: 16, color: textMutedColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Item Cost', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ValueListenableBuilder<bool>(
                              valueListenable: ProfitVisibilityService().isHiddenNotifier,
                              builder: (context, _, __) {
                                return Text(
                                  ProfitVisibilityService().format(sales.totalCost, decimals: 0),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textColor),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 24, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 6),
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.pending_actions_rounded, size: 16, color: sales.totalDue > 0 ? AppColors.error : AppColors.textMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Sales Dues', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('\u20B9${sales.totalDue.toStringAsFixed(0)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: sales.totalDue > 0 ? AppColors.error : textColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPurchaseSummaryCard(PurchaseSummary purchases) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return CustomCard(
      onTap: () => NavUtils.pushNamed(
        context,
        AppRoutes.purchases,
        arguments: {'period': _selectedPeriod, 'customRange': _customDateRange},
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.shopping_bag_rounded, color: Colors.purple, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Inventory Purchases', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text('View All \u2192', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.purple)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total Purchases', style: TextStyle(fontSize: 11, color: textMutedColor)),
                    const SizedBox(height: 4),
                    Text('\u20B9${purchases.totalPurchases.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.purple), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Orders', style: TextStyle(fontSize: 11, color: textMutedColor)),
                    const SizedBox(height: 4),
                    Text('${purchases.totalCount}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: textColor), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isDark ? AppColors.darkBorder : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.payments_rounded, size: 16, color: Colors.purple),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Amount Paid', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('\u20B9${purchases.totalPaid.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.purple), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 24, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.report_problem_rounded, size: 16, color: purchases.totalOutstanding > 0 ? AppColors.error : AppColors.textMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Purchase Dues', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('\u20B9${purchases.totalOutstanding.toStringAsFixed(0)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: purchases.totalOutstanding > 0 ? AppColors.error : textColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRepairSummaryCard(RepairSummary repairs) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    final profitMargin = repairs.totalEarnings > 0
        ? ((repairs.netProfit / repairs.totalEarnings) * 100.0).clamp(0.0, 100.0)
        : 0.0;

    return CustomCard(
      onTap: () => _navigateToTab(1, AppRoutes.repairs),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.build_circle_rounded, color: AppColors.warning, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Repair Jobs & Net Profit', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _navigateToTab(1, AppRoutes.repairs),
                child: const Text('View All \u2192', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.warning)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Top Row: Revenue, Net Profit, and Active Jobs
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Repair Revenue', style: TextStyle(fontSize: 11, color: textMutedColor)),
                    const SizedBox(height: 4),
                    Text('\u20B9${repairs.totalEarnings.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.warning), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Net Profit', style: TextStyle(fontSize: 11, color: textMutedColor)),
                        ValueListenableBuilder<bool>(
                          valueListenable: ProfitVisibilityService().isHiddenNotifier,
                          builder: (context, isHidden, _) {
                            if (isHidden || profitMargin <= 0) return const SizedBox.shrink();
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: Text(
                                    '+${profitMargin.toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProfitText(
                      amount: repairs.netProfit,
                      prefix: '₹',
                      decimals: 0,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Active Jobs', style: TextStyle(fontSize: 11, color: textMutedColor)),
                  const SizedBox(height: 4),
                  Text('${repairs.activeRepairsCount}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: textColor)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Breakdown Row: Parts Cost, Tech Payout, Ready, Dues
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isDark ? AppColors.darkBorder : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Parts Cost', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      ValueListenableBuilder<bool>(
                        valueListenable: ProfitVisibilityService().isHiddenNotifier,
                        builder: (context, _, __) {
                          return Text(
                            ProfitVisibilityService().format(repairs.partsCost, decimals: 0),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Container(height: 22, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tech Payout', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      ValueListenableBuilder<bool>(
                        valueListenable: ProfitVisibilityService().isHiddenNotifier,
                        builder: (context, _, __) {
                          return Text(
                            ProfitVisibilityService().format(repairs.technicianCost, decimals: 0),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Container(height: 22, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Ready', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('${repairs.readyCount} Jobs', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.accent), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                Container(height: 22, width: 1, color: isDark ? AppColors.darkBorder : const Color(0xFFCBD5E1)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Repair Dues', style: TextStyle(fontSize: 10, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('\u20B9${repairs.totalDue.toStringAsFixed(0)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: repairs.totalDue > 0 ? AppColors.error : textColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventorySummaryCard(InventorySummary inventory) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return CustomCard(
      onTap: () => NavUtils.pushNamed(context, AppRoutes.inventory),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(Icons.inventory_2_rounded, color: AppColors.accent, size: 20),
              if (inventory.lowStockCount > 0)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(10)),
                      child: Text('${inventory.lowStockCount} Low', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.error), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Inventory Stock', style: TextStyle(fontSize: 12, color: textMutedColor), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('\u20B9${inventory.totalStockValue.toStringAsFixed(0)}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text('${inventory.totalItems} Total Items', style: TextStyle(fontSize: 11, color: textMutedColor), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildExpenseSummaryCard(ExpenseSummary expenses) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return CustomCard(
      onTap: () => NavUtils.pushNamed(
        context,
        AppRoutes.expenses,
        arguments: {'period': _selectedPeriod, 'customRange': _customDateRange},
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(Icons.receipt_long_rounded, color: AppColors.secondary, size: 20),
              if (expenses.topCategory != null)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Top: ${expenses.topCategory!.name}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Shop Expenses', style: TextStyle(fontSize: 12, color: textMutedColor), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            '\u20B9${expenses.totalExpensesSum.toStringAsFixed(0)}',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            expenses.topCategory != null ? 'Category: ${expenses.topCategory!.name}' : 'General Expenses',
            style: TextStyle(fontSize: 11, color: textMutedColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildFastActionsGrid() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildActionTile('Quick Sale', Icons.flash_on_rounded, Colors.amber.shade800, () async {
            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'create quick sales');
            if (ok && mounted) NavUtils.pushNamed(context, AppRoutes.quickSale);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Add Repair', Icons.handyman_rounded, AppColors.primary, () async {
            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'create repair tickets');
            if (ok && mounted) NavUtils.pushNamed(context, AppRoutes.createRepair);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Add Purchase', Icons.add_shopping_cart_rounded, Colors.purple, () async {
            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'manage inventory purchases');
            if (ok && mounted) NavUtils.pushNamed(context, AppRoutes.addPurchase);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Add Expense', Icons.post_add_rounded, AppColors.secondary, () async {
            final ok = await SubscriptionGuard.checkAndGuard(context, actionName: 'manage expenses');
            if (ok && mounted) NavUtils.pushNamed(context, AppRoutes.addExpense);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Staff Members', Icons.badge_rounded, const Color(0xFF6366F1), () {
            NavUtils.pushNamed(context, AppRoutes.staff);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Technicians', Icons.build_circle_rounded, const Color(0xFF0EA5E9), () {
            NavUtils.pushNamed(context, AppRoutes.technicians);
          }),
          const SizedBox(width: 8),
          _buildActionTile('Visiting Card', Icons.qr_code_2_rounded, const Color(0xFF059669), () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DigitalVisitingCardScreen()),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildActionTile(String title, IconData icon, Color color, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStructuredModulesList() {
    return Column(
      children: [
        _buildModuleCard(
          title: 'Staff Members',
          desc: 'Staff app logins & module permissions',
          icon: Icons.badge_rounded,
          color: const Color(0xFF6366F1),
          onTap: () => NavUtils.pushNamed(context, AppRoutes.staff),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Repair Technicians',
          desc: 'Technician repair tickets, earnings & payouts',
          icon: Icons.build_circle_rounded,
          color: const Color(0xFF0EA5E9),
          onTap: () => NavUtils.pushNamed(context, AppRoutes.technicians),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Inventory Purchase & Vendors',
          desc: 'Manage supplier purchases, vendor payments & stock orders',
          icon: Icons.shopping_bag_rounded,
          color: Colors.purple,
          onTap: () => NavUtils.pushNamed(context, AppRoutes.purchases),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Customers Directory',
          desc: 'Customer profiles, contact numbers & purchase/repair history',
          icon: Icons.people_alt_rounded,
          color: AppColors.primary,
          onTap: () => NavUtils.pushNamed(context, AppRoutes.customers),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Warranty & Rework Claims',
          desc: 'Track device repair warranties & rework claims',
          icon: Icons.verified_user_rounded,
          color: AppColors.secondary,
          onTap: () => NavUtils.pushNamed(context, AppRoutes.warranties),
        ),
        const SizedBox(height: 10),
        if (_hasCashRegisterAccess) ...[
          _buildModuleCard(
            title: 'Cash & Money Register',
            desc: 'Daily opening & closing cash, online collection & day book',
            icon: Icons.point_of_sale_rounded,
            color: const Color(0xFF0D9488),
            isNew: true,
            onTap: () => NavUtils.pushNamed(context, AppRoutes.cashRegister),
          ),
          const SizedBox(height: 10),
        ],
        _buildModuleCard(
          title: 'Reports & Business Analytics',
          desc: 'Sales reports, repair stats, expense summary & CSV exports',
          icon: Icons.analytics_rounded,
          color: AppColors.accent,
          onTap: () => NavUtils.pushNamed(context, AppRoutes.reportsHub),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Device Models & IMEI Database',
          desc: 'Search customer devices, IMEI numbers & models',
          icon: Icons.phone_android_rounded,
          color: AppColors.textSecondary,
          onTap: () => NavUtils.pushNamed(context, AppRoutes.deviceSearch),
        ),
        const SizedBox(height: 10),
        _buildModuleCard(
          title: 'Visiting Card & Shop Location',
          desc: 'Free Google Maps QR, UPI payment code & 1-tap WhatsApp sharing',
          icon: Icons.qr_code_2_rounded,
          color: const Color(0xFF059669),
          isNew: true,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DigitalVisitingCardScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildModuleCard({
    required String title,
    required String desc,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool isNew = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return CustomCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isNew) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(desc, style: TextStyle(fontSize: 11, color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
        ],
      ),
    );
  }

  Widget _buildAttentionCard(AttentionItem item) {
    final type = item.type;
    final title = item.title;
    final subtitle = item.subtitle;

    Color iconColor = AppColors.warning;
    IconData iconData = Icons.warning_amber_rounded;

    if (type == 'out_of_stock' || type == 'vendor_dues') {
      iconColor = AppColors.error;
      iconData = Icons.error_outline_rounded;
    } else if (type == 'ready_repair') {
      iconColor = AppColors.accent;
      iconData = Icons.task_alt_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: CustomCard(
        onTap: () => _handleAttentionTap(item),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: iconColor.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
              child: Icon(iconData, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

        void _handleAttentionTap(AttentionItem item) {
    String route = item.actionRoute.toLowerCase().replaceAll('/', '');
    String filterArg = (item.filter.isNotEmpty && item.filter != 'all') ? item.filter : item.type;

    if (item.type == 'out_of_stock' || item.type == 'low_stock') {
      route = 'inventory';
      filterArg = item.type;
    } else if (item.type == 'ready_repair') {
      route = 'repairs';
      filterArg = 'ready';
    } else if (item.type == 'customer_dues') {
      route = 'sales';
      filterArg = 'due';
    } else if (item.type == 'vendor_dues') {
      route = 'vendors';
      filterArg = 'vendor_dues';
    } else if (item.type == 'expiring_warranty') {
      route = 'warranties';
      filterArg = 'expiring_soon';
    }

    switch (route) {
      case 'inventory':
      case 'stock':
        NavUtils.pushNamed(context, AppRoutes.inventory, arguments: filterArg);
        break;
      case 'repairs':
      case 'open_repairs':
        NavUtils.pushNamed(context, AppRoutes.repairs, arguments: filterArg);
        break;
      case 'purchases':
      case 'open_purchases':
        NavUtils.pushNamed(context, AppRoutes.purchases, arguments: filterArg);
        break;
      case 'vendors':
        NavUtils.pushNamed(context, AppRoutes.vendors);
        break;
      case 'sales':
        NavUtils.pushNamed(context, AppRoutes.sales, arguments: filterArg);
        break;
      case 'warranties':
        NavUtils.pushNamed(context, AppRoutes.warranties, arguments: filterArg);
        break;
      default:
        break;
    }
  }

  void _showSubscriptionExpiryDialog(int daysRemaining) {
    final isExpired = daysRemaining <= 0;
    final hasPoints = _referralPoints > 0;
    showDialog(
      context: context,
      barrierDismissible: !isExpired,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isExpired ? AppColors.errorLight : AppColors.warning.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isExpired ? Icons.error_outline_rounded : Icons.timer_outlined,
                  color: isExpired ? AppColors.error : AppColors.warning,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isExpired ? 'Subscription Expired!' : 'Subscription Expiring Soon!',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isExpired ? AppColors.error : AppColors.warning,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isExpired
                    ? 'Your shop subscription plan has expired. Please renew your plan to create or edit records in your shop.'
                    : 'Only $daysRemaining days remaining on your active subscription plan! Please renew your plan now to continue uninterrupted access to sales billing, repair tracking, and profit intelligence.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              if (hasPoints) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_referralPoints.toStringAsFixed(2)} Points Available (₹${_referralPoints.toStringAsFixed(2)})',
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Use your reward points at checkout to save on renewal!',
                              style: TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isExpired ? AppColors.error : AppColors.warning,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    NavUtils.pushNamed(context, AppRoutes.subscription);
                  },
                  icon: const Icon(Icons.star_rounded, size: 18),
                  label: Text(
                    hasPoints ? 'Use Points & Renew Plan' : 'Renew Plan Now',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscountBanner(Map<String, dynamic> banner) {
    final rawPercent = banner['percent'];
    final num percentNum = (rawPercent is num) ? rawPercent : (num.tryParse(rawPercent?.toString() ?? '0') ?? 0);
    final String percentStr = percentNum % 1 == 0 ? percentNum.toInt().toString() : percentNum.toString();
    final bool isOneTime = banner['is_one_time'] == true;
    final String? note = banner['note'] as String?;

    return InkWell(
      onTap: () {
        Navigator.of(context).pushNamed(AppRoutes.subscription);
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF14B8A6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0D9488).withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.local_offer_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Special $percentStr% OFF Offer!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isOneTime) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade300,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '1-TIME',
                            style: TextStyle(
                              color: Colors.black87,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    (note != null && note.isNotEmpty) ? note : 'Exclusive subscription discount for your shop! Tap to claim.',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.88),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Claim',
                    style: TextStyle(
                      color: Color(0xFF0F766E),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF0F766E)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDiscountPromotionalDialog(Map<String, dynamic> banner) {
    final rawPercent = banner['percent'];
    final num percentNum = (rawPercent is num) ? rawPercent : (num.tryParse(rawPercent?.toString() ?? '0') ?? 0);
    final String percentStr = percentNum % 1 == 0 ? percentNum.toInt().toString() : percentNum.toString();
    final bool isOneTime = banner['is_one_time'] == true;
    final String? note = banner['note'] as String?;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 8,
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: Theme.of(ctx).cardColor,
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF059669), Color(0xFF10B981)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withOpacity(0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.celebration_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Exclusive $percentStr% Discount!',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    if (isOneTime)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, size: 14, color: Colors.amber.shade800),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'One-Time Use Only',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.amber.shade900,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Text(
                      (note != null && note.isNotEmpty)
                          ? note
                          : 'A special $percentStr% discount has been applied to your shop subscription. Upgrade or renew your plan now to lock in this special price!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: Theme.of(ctx).textTheme.bodyMedium?.color?.withOpacity(0.8),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 2,
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.of(context).pushNamed(AppRoutes.subscription);
                        },
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text(
                          'Claim & View Discounted Plans',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.grey.shade600,
                      ),
                      child: const Text('Remind Me Later', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 22, color: Colors.grey),
                  splashRadius: 20,
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
