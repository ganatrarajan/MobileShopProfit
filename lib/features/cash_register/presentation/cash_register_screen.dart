import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_feedback.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/status_badge.dart';
import '../../purchase/data/purchase_repository.dart';
import '../../repair/data/repair_repository.dart';
import '../../sales/data/sale_repository.dart';
import '../../settings/presentation/widgets/security_pin_dialogs.dart';
import '../../used_mobile/data/used_mobile_repository.dart';
import '../data/cash_register_repository.dart';
import '../models/cash_register_models.dart';

class CashRegisterScreen extends StatefulWidget {
  const CashRegisterScreen({super.key});

  @override
  State<CashRegisterScreen> createState() => _CashRegisterScreenState();
}

class _CashRegisterScreenState extends State<CashRegisterScreen>
    with SingleTickerProviderStateMixin {
  final CashRegisterRepository _repo = CashRegisterRepository();
  late TabController _tabController;

  String _selectedDate = DateTime.now().toIso8601String().split('T')[0];
  String _modeFilter = 'all'; // all, cash, online
  String _directionFilter = 'all'; // all, in, out

  CashRegisterSummary? _summary;
  bool _isLoading = true;
  bool _isOwner = true;
  String? _error;

  // History state
  final ScrollController _historyScroll = ScrollController();
  List<CashRegisterSession> _history = [];
  bool _historyLoading = true;
  bool _historyLoadingMore = false;
  int _historyPage = 1;
  int _historyLastPage = 1;
  int _historyTotal = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _historyScroll.addListener(_onHistoryScroll);
    AuthStorage().isOwner().then((val) {
      if (mounted && _isOwner != val) setState(() => _isOwner = val);
    });
    _fetchSummary();
    _fetchHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _historyScroll.dispose();
    super.dispose();
  }

  void _onHistoryScroll() {
    if (_historyScroll.hasClients &&
        _historyScroll.position.pixels >= _historyScroll.position.maxScrollExtent - 200 &&
        !_historyLoading &&
        !_historyLoadingMore &&
        _historyPage < _historyLastPage) {
      _loadMoreHistory();
    }
  }

  Future<void> _fetchSummary() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _repo.getSummary(
      date: _selectedDate,
      mode: _modeFilter,
      direction: _directionFilter,
    );
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() {
        _summary = res.data;
        _isLoading = false;
      });
    } else {
      setState(() {
        _error = res.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _historyLoading = true;
      _historyPage = 1;
    });
    final res = await _repo.getHistory(page: 1);
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() {
        _history = res.data!.sessions;
        _historyPage = res.data!.currentPage;
        _historyLastPage = res.data!.lastPage;
        _historyTotal = res.data!.total;
        _historyLoading = false;
      });
    } else {
      setState(() => _historyLoading = false);
    }
  }

  Future<void> _loadMoreHistory() async {
    if (_historyLoadingMore || _historyPage >= _historyLastPage) return;
    setState(() => _historyLoadingMore = true);
    final res = await _repo.getHistory(page: _historyPage + 1);
    if (!mounted) return;
    setState(() => _historyLoadingMore = false);
    if (res.success && res.data != null) {
      setState(() {
        _history.addAll(res.data!.sessions);
        _historyPage = res.data!.currentPage;
        _historyLastPage = res.data!.lastPage;
        _historyTotal = res.data!.total;
      });
    }
  }

  Future<void> _openTimelineEntry(CashTimelineEntry item) async {
    if (item.isManual) return;

    if (item.source == 'Expense') {
      await Navigator.pushNamed(context, AppRoutes.expenses);
      _fetchSummary();
      return;
    }
    if (item.source == 'Technician') {
      await Navigator.pushNamed(context, AppRoutes.technicians);
      _fetchSummary();
      return;
    }

    final entityId = item.entityId;
    if (entityId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      if (item.source == 'Repair') {
        final res = await RepairRepository().getRepairDetails(entityId);
        if (mounted) Navigator.pop(context);
        if (mounted && res.success && res.data != null) {
          await Navigator.pushNamed(context, AppRoutes.repairDetails, arguments: res.data);
          _fetchSummary();
        }
      } else if (item.source == 'Sale') {
        final res = await SaleRepository().getSaleDetails(entityId);
        if (mounted) Navigator.pop(context);
        if (mounted && res.success && res.data != null) {
          await Navigator.pushNamed(context, AppRoutes.saleDetails, arguments: res.data);
          _fetchSummary();
        }
      } else if (item.source == 'Used Mobile' || item.source == 'Used Purchase') {
        final mobile = await UsedMobileRepository().getDetails(entityId);
        if (mounted) Navigator.pop(context);
        if (mounted && mobile != null) {
          await Navigator.pushNamed(context, AppRoutes.usedMobileDetails, arguments: mobile);
          _fetchSummary();
        }
      } else if (item.source == 'Vendor') {
        final res = await PurchaseRepository().getVendorDetails(entityId);
        if (mounted) Navigator.pop(context);
        if (mounted && res.success && res.data != null) {
          await Navigator.pushNamed(context, AppRoutes.vendorDetails, arguments: res.data);
          _fetchSummary();
        }
      } else {
        if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _reopenDayWithPin() async {
    final pin = await SecurityPinPromptDialog.show(
      context,
      title: 'Re-Open Day Register',
      message: 'Enter your 4-digit Admin Security PIN to re-open ${DateHelper.formatDate(_selectedDate)}.',
      confirmLabel: 'Re-Open Day',
      onConfirmAction: (enteredPin) => _repo.reopenDay(date: _selectedDate, securityPin: enteredPin),
    );
    if (pin != null && mounted) {
      await _fetchSummary();
      _fetchHistory();
      if (mounted) {
        AppFeedback.showSuccess(context, title: 'Re-Opened', message: 'Day register is open for edits.');
      }
    }
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2022),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      final ymd =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() => _selectedDate = ymd);
      _fetchSummary();
    }
  }

  void _showSearchablePicker({
    required String title,
    required List<Map<String, String>> options,
    required String current,
    required ValueChanged<String> onSelected,
  }) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = options.where((o) => q.isEmpty || o['label']!.toLowerCase().contains(q)).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final opt = filtered[idx];
                        final sel = opt['value'] == current;
                        return ListTile(
                          dense: true,
                          title: Text(
                            opt['label']!,
                            style: TextStyle(fontWeight: sel ? FontWeight.bold : FontWeight.w500, color: sel ? AppColors.primary : null),
                          ),
                          trailing: sel ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20) : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            onSelected(opt['value']!);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showOpenDaySheet() {
    final s = _summary;
    final cashCtrl = TextEditingController(
      text: (s != null ? (s.isOpened ? s.openingCash : s.suggestedOpeningCash) : 0).toStringAsFixed(0),
    );
    final onlineCtrl = TextEditingController(
      text: (s?.openingOnline ?? 0).toStringAsFixed(0),
    );
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Opening Balance — ${DateHelper.formatDate(_selectedDate)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                if (s != null && !s.isOpened && s.suggestedOpeningCash > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Carried forward from last closing: ₹${s.suggestedOpeningCash.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.success, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: cashCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Opening Cash in Drawer (₹)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: onlineCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Opening Online / Bank (₹) (Optional)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.account_balance_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          final oc = double.tryParse(cashCtrl.text.trim()) ?? 0;
                          final oo = double.tryParse(onlineCtrl.text.trim()) ?? 0;
                          setSheetState(() => saving = true);
                          final res = await _repo.openDay(date: _selectedDate, openingCash: oc, openingOnline: oo);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            if (res.success && res.data != null) {
                              setState(() => _summary = res.data);
                              _fetchHistory();
                              AppFeedback.showSuccess(context, title: 'Opened', message: res.message);
                            } else {
                              AppFeedback.showError(context, title: 'Error', message: res.message);
                            }
                          }
                        },
                  child: saving
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Save Opening Balance', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddEntrySheet() {
    String entryType = 'cash_in';
    final amountCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool saving = false;

    const typeOptions = [
      {'value': 'cash_in', 'label': 'Cash In (Add Cash / Float)'},
      {'value': 'cash_out', 'label': 'Cash Out (Owner Withdrawal)'},
      {'value': 'online_in', 'label': 'Online / UPI In'},
      {'value': 'online_out', 'label': 'Online / UPI Out'},
      {'value': 'bank_deposit', 'label': 'Bank Deposit (Cash → Bank)'},
      {'value': 'cash_withdraw', 'label': 'Bank Withdrawal (Bank → Cash)'},
    ];

    String typeLabel(String val) =>
        typeOptions.firstWhere((e) => e['value'] == val, orElse: () => typeOptions.first)['label']!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Add Manual Money Entry', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () {
                      _showSearchablePicker(
                        title: 'Select Entry Type',
                        options: typeOptions,
                        current: entryType,
                        onSelected: (val) => setSheetState(() => entryType = val),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Entry Type',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.swap_horiz_rounded),
                        suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                      ),
                      child: Text(typeLabel(entryType), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹) *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.currency_rupee_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: categoryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Title / Reason (Optional)',
                      hintText: 'e.g. Morning Change / Owner Withdrawal / Bank Deposit',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.label_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                            if (amt <= 0) {
                              AppFeedback.showError(context, title: 'Invalid Amount', message: 'Enter amount greater than 0.');
                              return;
                            }
                            setSheetState(() => saving = true);
                            final res = await _repo.addTransaction(
                              date: _selectedDate,
                              type: entryType,
                              amount: amt,
                              category: categoryCtrl.text.trim(),
                              notes: notesCtrl.text.trim(),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              if (res.success && res.data != null) {
                                setState(() => _summary = res.data);
                                AppFeedback.showSuccess(context, title: 'Saved', message: res.message);
                              } else {
                                AppFeedback.showError(context, title: 'Error', message: res.message);
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Save Entry', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showCloseDaySheet() {
    final s = _summary;
    if (s == null) return;

    final expected = s.expectedCash;
    final actualCtrl = TextEditingController(text: expected.toStringAsFixed(0));
    final notesCtrl = TextEditingController();
    final Map<String, TextEditingController> denomCtrls = {
      '500': TextEditingController(),
      '200': TextEditingController(),
      '100': TextEditingController(),
      '50': TextEditingController(),
      '20': TextEditingController(),
      '10': TextEditingController(),
      'coins': TextEditingController(),
    };
    bool useDenom = false;
    bool saving = false;

    double calcDenomTotal() {
      double total = 0;
      denomCtrls.forEach((k, ctrl) {
        final cnt = int.tryParse(ctrl.text.trim()) ?? 0;
        if (k == 'coins') {
          total += cnt;
        } else {
          total += cnt * (int.tryParse(k) ?? 0);
        }
      });
      return total;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final actualVal = double.tryParse(actualCtrl.text.trim()) ?? 0;
          final diff = actualVal - expected;
          final diffColor = diff == 0 ? AppColors.success : (diff < 0 ? AppColors.error : Colors.blue.shade700);
          final diffText = diff == 0
              ? 'Matched (₹0 difference)'
              : (diff < 0 ? 'Shortage: -₹${diff.abs().toStringAsFixed(2)}' : 'Excess: +₹${diff.toStringAsFixed(2)}');

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Close Day Register — ${DateHelper.formatDate(_selectedDate)}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text('Expected Cash in Drawer:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          ),
                          const SizedBox(width: 8),
                          Text('₹${expected.toStringAsFixed(2)}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.blue.shade900)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use Note Denomination Counter', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      value: useDenom,
                      onChanged: (v) {
                        setSheetState(() {
                          useDenom = v;
                          if (v) {
                            actualCtrl.text = calcDenomTotal().toStringAsFixed(0);
                          }
                        });
                      },
                    ),
                    if (useDenom) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: denomCtrls.entries.map((e) {
                          return SizedBox(
                            width: 96,
                            child: TextField(
                              controller: e.value,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setSheetState(() {
                                actualCtrl.text = calcDenomTotal().toStringAsFixed(0);
                              }),
                              decoration: InputDecoration(
                                labelText: e.key == 'coins' ? 'Coins ₹' : '₹${e.key} ×',
                                isDense: true,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: actualCtrl,
                      readOnly: useDenom,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setSheetState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Actual Counted Cash (₹)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: diffColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(diffText, style: TextStyle(color: diffColor, fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Closing Notes (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              final actual = double.tryParse(actualCtrl.text.trim()) ?? 0;
                              final Map<String, int>? denoms = useDenom
                                  ? denomCtrls.map((k, c) => MapEntry(k, int.tryParse(c.text.trim()) ?? 0))
                                  : null;
                              setSheetState(() => saving = true);
                              final res = await _repo.closeDay(
                                date: _selectedDate,
                                actualClosingCash: actual,
                                denominations: denoms,
                                closingNotes: notesCtrl.text.trim(),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                if (res.success && res.data != null) {
                                  setState(() => _summary = res.data);
                                  _fetchHistory();
                                  AppFeedback.showSuccess(context, title: 'Day Closed', message: res.message);
                                } else {
                                  AppFeedback.showError(context, title: 'Error', message: res.message);
                                }
                              }
                            },
                      child: saving
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Confirm & Close Day', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Cash & Money Register',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16.5),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, color: Colors.white, size: 15),
            label: Text(DateHelper.formatDate(_selectedDate), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: () {
              _fetchSummary();
              _fetchHistory();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Day Book'),
            Tab(text: 'Closing History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDayBookTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildDayBookTab() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: AppColors.error)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _fetchSummary, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final s = _summary!;
    final isClosed = s.isClosed;

    return RefreshIndicator(
      onRefresh: _fetchSummary,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Session Status Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBadge(
                      label: isClosed ? 'DAY CLOSED' : (s.isOpened ? 'REGISTER OPEN' : 'NOT OPENED'),
                      backgroundColor: isClosed ? Colors.grey.shade200 : (s.isOpened ? Colors.green.shade100 : Colors.amber.shade100),
                      textColor: isClosed ? Colors.grey.shade800 : (s.isOpened ? Colors.green.shade800 : Colors.amber.shade900),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Opening Cash: ₹${s.openingCash.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (!isClosed)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _showOpenDaySheet,
                    child: Text(s.isOpened ? 'Edit Opening' : 'Open Day', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Cash vs Online Split Cards
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('CASH IN DRAWER', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '₹${(isClosed ? (s.session?.actualClosingCash ?? s.expectedCash) : s.expectedCash).toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('+ In: ₹${s.cashIn.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11.5, color: AppColors.success, fontWeight: FontWeight.w600)),
                      Text('- Out: ₹${s.cashOut.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11.5, color: AppColors.error, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.teal.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ONLINE / BANK', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '₹${s.netOnline.toStringAsFixed(0)}',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.teal.shade700),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('+ In: ₹${s.onlineIn.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11.5, color: AppColors.success, fontWeight: FontWeight.w600)),
                      Text('- Out: ₹${s.onlineOut.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11.5, color: AppColors.error, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (!isClosed)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _showAddEntrySheet,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Entry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _showCloseDaySheet,
                    icon: const Icon(Icons.lock_clock_rounded, size: 18),
                    label: const Text('Close Day', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
              ],
            )
          else if (s.session?.cashDifference != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Closed • Expected: ₹${s.session!.expectedClosingCash?.toStringAsFixed(0)} | Actual: ₹${s.session!.actualClosingCash?.toStringAsFixed(0)} | Diff: ₹${s.session!.cashDifference?.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (_isOwner) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _reopenDayWithPin,
                      icon: const Icon(Icons.lock_open_rounded, size: 15),
                      label: const Text('Re-Open', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          // Filter Row (Searchable Bottom Sheets)
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _showSearchablePicker(
                    title: 'Filter by Mode',
                    options: const [
                      {'value': 'all', 'label': 'All Modes'},
                      {'value': 'cash', 'label': 'Cash Only'},
                      {'value': 'online', 'label': 'Online / Bank Only'},
                    ],
                    current: _modeFilter,
                    onSelected: (v) {
                      setState(() => _modeFilter = v);
                      _fetchSummary();
                    },
                  ),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _modeFilter != 'all' ? AppColors.primary : AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _modeFilter == 'all' ? 'All Modes' : _modeFilter.toUpperCase(),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => _showSearchablePicker(
                    title: 'Filter by Flow',
                    options: const [
                      {'value': 'all', 'label': 'All In & Out'},
                      {'value': 'in', 'label': 'Money In (+)'},
                      {'value': 'out', 'label': 'Money Out (-)'},
                    ],
                    current: _directionFilter,
                    onSelected: (v) {
                      setState(() => _directionFilter = v);
                      _fetchSummary();
                    },
                  ),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _directionFilter != 'all' ? AppColors.primary : AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _directionFilter == 'all' ? 'All In & Out' : (_directionFilter == 'in' ? 'Money In (+)' : 'Money Out (-)'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Text('Day Book (${s.timeline.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (s.timeline.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text('No transactions recorded for this date.', style: TextStyle(color: AppColors.textMuted))),
            )
          else
            ...s.timeline.map((item) {
              final isIn = item.direction == 'in';
              final color = isIn ? AppColors.success : AppColors.error;
              final timeStr = (item.timestamp != null && item.timestamp!.isNotEmpty)
                  ? DateHelper.formatTime(item.timestamp)
                  : '';
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  onTap: !item.isManual ? () => _openTimelineEntry(item) : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: color.withOpacity(0.12),
                    child: Icon(isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, color: color, size: 18),
                  ),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5), overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${isIn ? '+' : '-'}₹${item.amount.toStringAsFixed(0)}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(
                            label: item.source.toUpperCase(),
                            backgroundColor: AppColors.primary.withOpacity(0.1),
                            textColor: AppColors.primary,
                          ),
                          StatusBadge(
                            label: item.methodLabel,
                            backgroundColor: item.mode == 'cash' ? Colors.amber.shade100 : Colors.teal.shade50,
                            textColor: item.mode == 'cash' ? Colors.amber.shade900 : Colors.teal.shade800,
                          ),
                          if (timeStr.isNotEmpty)
                            Text(timeStr, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                        ],
                      ),
                      if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(item.subtitle!, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                      ],
                      if (item.notes != null && item.notes!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(item.notes!, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                      ],
                    ],
                  ),
                  trailing: (item.isManual && !isClosed && item.transactionId != null)
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 20),
                          onPressed: () async {
                            final res = await _repo.deleteTransaction(item.transactionId!);
                            if (mounted && res.success && res.data != null) {
                              setState(() => _summary = res.data);
                            }
                          },
                        )
                      : (!item.isManual
                          ? const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 20)
                          : null),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_historyLoading) return const Center(child: CircularProgressIndicator());
    if (_history.isEmpty) {
      return const Center(child: Text('No cash register history yet.', style: TextStyle(color: AppColors.textMuted)));
    }
    return RefreshIndicator(
      onRefresh: _fetchHistory,
      child: ListView.builder(
        controller: _historyScroll,
        padding: const EdgeInsets.all(14),
        itemCount: _history.length + 1,
        itemBuilder: (ctx, i) {
          if (i == _history.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Text('Showing ${_history.length} of $_historyTotal days', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  if (_historyPage < _historyLastPage) ...[
                    const SizedBox(height: 8),
                    _historyLoadingMore
                        ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : OutlinedButton(onPressed: _loadMoreHistory, child: const Text('Load More')),
                  ],
                ],
              ),
            );
          }
          final h = _history[i];
          final isClosed = h.status == 'closed';
          final diff = h.cashDifference ?? 0;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      DateHelper.formatDate(h.registerDate),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(
                    label: isClosed ? 'CLOSED' : 'OPEN',
                    backgroundColor: isClosed ? Colors.grey.shade200 : Colors.green.shade100,
                    textColor: isClosed ? Colors.grey.shade800 : Colors.green.shade800,
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Opening: ₹${h.openingCash.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12)),
                    if (isClosed)
                      Text(
                        'Expected: ₹${(h.expectedClosingCash ?? 0).toStringAsFixed(0)}  •  Actual: ₹${(h.actualClosingCash ?? 0).toStringAsFixed(0)}  •  Diff: ${diff >= 0 ? '+' : ''}₹${diff.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: diff == 0 ? AppColors.success : (diff < 0 ? AppColors.error : Colors.blue.shade700),
                        ),
                      ),
                  ],
                ),
              ),
              onTap: () {
                setState(() => _selectedDate = h.registerDate);
                _tabController.animateTo(0);
                _fetchSummary();
              },
            ),
          );
        },
      ),
    );
  }
}
