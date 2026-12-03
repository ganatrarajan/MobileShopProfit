import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/purchase_repository.dart';
import '../models/vendor.dart';
import '../models/purchase.dart';
import 'purchase_details_screen.dart';
import 'widgets/quick_add_vendor_modal.dart';

class VendorDetailsScreen extends StatefulWidget {
  final Vendor vendor;

  const VendorDetailsScreen({
    super.key,
    required this.vendor,
  });

  @override
  State<VendorDetailsScreen> createState() => _VendorDetailsScreenState();
}

class _VendorDetailsScreenState extends State<VendorDetailsScreen> {
  late Vendor _vendor;
  List<Purchase> _purchases = [];
  bool _isLoading = false;
  final PurchaseRepository _repository = PurchaseRepository();

  @override
  void initState() {
    super.initState();
    _vendor = widget.vendor;
    _fetchDetails();
  }

  Future<void> _fetchDetails() async {
    setState(() => _isLoading = true);
    final response = await _repository.getVendorDetails(_vendor.id);
    if (mounted) setState(() => _isLoading = false);

    if (response.success && response.data != null) {
      if (mounted) {
        setState(() {
          _vendor = response.data!;
        });
      }
    }

    final pRes = await _repository.getPurchases(vendorId: _vendor.id.toString(), perPage: 100);
    if (mounted && pRes.success && pRes.data != null) {
      setState(() {
        _purchases = pRes.data!.purchases;
      });
    }
  }

  Future<void> _openEditVendor() async {
    final updated = await QuickAddVendorModal.show(context, vendorToEdit: _vendor);
    if (updated != null) {
      _fetchDetails();
    }
  }

  void _showAdjustBalanceSheet() {
    String adjType = 'add_due';
    final amountController = TextEditingController();
    final notesController = TextEditingController();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  18,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Adjust Balance — ${_vendor.name}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    Text(
                      'Opening Balance: ₹${_vendor.openingBalance.toStringAsFixed(2)}  •  Total Outstanding: ₹${_vendor.outstandingAmount.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('+ Add Outstanding'),
                          selected: adjType == 'add_due',
                          selectedColor: AppColors.error.withOpacity(0.15),
                          onSelected: (_) => setSheetState(() => adjType = 'add_due'),
                        ),
                        ChoiceChip(
                          label: const Text('- Reduce Outstanding'),
                          selected: adjType == 'reduce_due',
                          selectedColor: AppColors.success.withOpacity(0.15),
                          onSelected: (_) => setSheetState(() => adjType = 'reduce_due'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Amount (₹)',
                        hintText: 'Enter amount',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: 'Reason / Note (Optional)',
                        hintText: 'e.g. Previous pending bill adjustment',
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
                      onPressed: isSaving
                          ? null
                          : () async {
                              final amt = double.tryParse(amountController.text.trim());
                              if (amt == null || amt < 0 || (adjType != 'set' && amt == 0)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Please enter a valid amount.'), backgroundColor: AppColors.error),
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              final res = await _repository.adjustVendorBalance(
                                vendorId: _vendor.id,
                                type: adjType,
                                amount: amt,
                                notes: notesController.text.trim(),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                if (res.success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Vendor balance updated'), backgroundColor: AppColors.success),
                                  );
                                  _fetchDetails();
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(res.message), backgroundColor: AppColors.error),
                                  );
                                }
                              }
                            },
                      child: isSaving
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Save Balance Adjustment', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showRecordVendorPaymentDialog() {
    final amountController = TextEditingController(text: _vendor.outstandingAmount.toStringAsFixed(2));
    final notesController = TextEditingController();
    String paymentMethod = 'cash';
    bool isSaving = false;

    const methodOptions = [
      {'value': 'cash', 'label': 'Cash'},
      {'value': 'upi', 'label': 'UPI'},
      {'value': 'bank_transfer', 'label': 'Bank Transfer'},
      {'value': 'card', 'label': 'Card'},
      {'value': 'cheque', 'label': 'Cheque'},
      {'value': 'other', 'label': 'Other'},
    ];

    String methodLabel(String val) =>
        methodOptions.firstWhere((m) => m['value'] == val, orElse: () => const {'value': 'cash', 'label': 'Cash'})['label']!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  18,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Record Payment — ${_vendor.name}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    Text(
                      'Total Outstanding: ₹${_vendor.outstandingAmount.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.error, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Payment Amount (₹)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.currency_rupee_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () {
                        final searchCtrl = TextEditingController();
                        showModalBottomSheet(
                          context: ctx,
                          isScrollControlled: true,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                          ),
                          builder: (mCtx) => StatefulBuilder(
                            builder: (mCtx, setMethodState) {
                              final q = searchCtrl.text.trim().toLowerCase();
                              final filtered = methodOptions
                                  .where((m) => q.isEmpty || m['label']!.toLowerCase().contains(q))
                                  .toList();
                              return SafeArea(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    MediaQuery.of(mCtx).viewInsets.bottom + 16,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Select Payment Method',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: searchCtrl,
                                        onChanged: (_) => setMethodState(() {}),
                                        decoration: InputDecoration(
                                          hintText: 'Search payment method...',
                                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                                          isDense: true,
                                          filled: true,
                                          fillColor: Colors.grey.shade100,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(10),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      ...filtered.map((m) {
                                        final selected = paymentMethod == m['value'];
                                        return ListTile(
                                          dense: true,
                                          title: Text(
                                            m['label']!,
                                            style: TextStyle(
                                              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                              color: selected ? AppColors.primary : null,
                                            ),
                                          ),
                                          trailing: selected
                                              ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20)
                                              : null,
                                          onTap: () {
                                            Navigator.pop(mCtx);
                                            setSheetState(() => paymentMethod = m['value']!);
                                          },
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Payment Method',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                          suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                        ),
                        child: Text(
                          methodLabel(paymentMethod),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: 'Note (Optional)',
                        hintText: 'e.g. Paid via UPI / Cash ref #',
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
                      onPressed: isSaving
                          ? null
                          : () async {
                              final amt = double.tryParse(amountController.text.trim()) ?? 0;
                              if (amt <= 0) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Please enter a valid amount.'), backgroundColor: AppColors.error),
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              final res = await _repository.recordVendorPayment(
                                vendorId: _vendor.id,
                                amount: amt,
                                paymentDate: DateTime.now().toIso8601String().split('T')[0],
                                paymentMethod: paymentMethod,
                                notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                if (res.success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Payment Recorded: ₹${amt.toStringAsFixed(2)}'), backgroundColor: AppColors.success),
                                  );
                                  _fetchDetails();
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(res.message), backgroundColor: AppColors.error),
                                  );
                                }
                              }
                            },
                      child: isSaving
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Save Payment', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _vendor.name,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: Colors.white),
            tooltip: 'Edit Vendor',
            onPressed: _openEditVendor,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: _fetchDetails,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchDetails,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // VENDOR SUMMARY METRICS
                    Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(_vendor.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.textPrimary)),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                                  tooltip: 'Edit Vendor Details',
                                  onPressed: _openEditVendor,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('Mobile: ${_vendor.phone}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                            if (_vendor.email != null && _vendor.email!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text('Email: ${_vendor.email}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                              ),
                            if (_vendor.gstNumber != null && _vendor.gstNumber!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text('GST: ${_vendor.gstNumber}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                              ),
                            if (_vendor.address != null && _vendor.address!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text('Address: ${_vendor.address}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                              ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Total Purchase', style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text('\u20B9${_vendor.totalPurchase.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary)),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Total Paid', style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text('\u20B9${_vendor.totalPaid.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.success)),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Outstanding', style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text('\u20B9${_vendor.outstandingAmount.toStringAsFixed(0)}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _vendor.outstandingAmount > 0 ? AppColors.error : AppColors.success)),
                                  ],
                                ),
                              ],
                            ),
                            if (_vendor.openingBalance != 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.amber.shade200),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Opening Balance (Prev. Due)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400E))),
                                      Text('₹${_vendor.openingBalance.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
                                    ],
                                  ),
                                ),
                              ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      side: const BorderSide(color: AppColors.primary),
                                      minimumSize: const Size(0, 44),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    icon: const Icon(Icons.tune_rounded, size: 16),
                                    label: const Text(
                                      'Adjust Balance',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                    onPressed: _showAdjustBalanceSheet,
                                  ),
                                ),
                                if (_vendor.outstandingAmount > 0) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        minimumSize: const Size(0, 44),
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      icon: const Icon(Icons.payment, color: Colors.white, size: 16),
                                      label: const Text(
                                        'Record Payment',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                                      ),
                                      onPressed: _showRecordVendorPaymentDialog,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_vendor.balanceAdjustments.isNotEmpty) ...[
                      const Text('Recent Balance Adjustments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary)),
                      const SizedBox(height: 8),
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _vendor.balanceAdjustments.length,
                        itemBuilder: (context, index) {
                          final adj = _vendor.balanceAdjustments[index];
                          final isAdd = adj.type == 'add_due' || adj.type == 'opening';
                          final isReduce = adj.type == 'reduce_due';
                          final label = adj.type == 'opening'
                              ? 'OPENING BALANCE'
                              : (isReduce ? 'REDUCED DUE' : (isAdd ? 'ADDED DUE' : 'BALANCE SET'));
                          final badgeBg = isReduce
                              ? Colors.green.shade100
                              : (adj.type == 'opening' ? Colors.amber.shade100 : Colors.red.shade100);
                          final badgeText = isReduce
                              ? Colors.green.shade800
                              : (adj.type == 'opening' ? Colors.amber.shade900 : Colors.red.shade800);
                          final sign = isReduce ? '-' : (adj.type == 'add_due' ? '+' : '');
                          final dateStr = adj.createdAt != null
                              ? DateHelper.formatDate(adj.createdAt!.toIso8601String())
                              : '';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundColor: badgeBg,
                                child: Icon(
                                  isReduce ? Icons.remove_rounded : Icons.add_rounded,
                                  color: badgeText,
                                  size: 18,
                                ),
                              ),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '$sign₹${adj.amount.toStringAsFixed(2)}',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: badgeText, fontSize: 15),
                                  ),
                                  StatusBadge(
                                    label: label,
                                    backgroundColor: badgeBg,
                                    textColor: badgeText,
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${dateStr.isNotEmpty ? '$dateStr  •  ' : ''}₹${adj.previousBalance.toStringAsFixed(0)} → ₹${adj.newBalance.toStringAsFixed(0)}',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                    ),
                                    if (adj.notes != null && adj.notes!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          adj.notes!,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_vendor.payments.isNotEmpty) ...[
                      const Text('Payment History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary)),
                      const SizedBox(height: 8),
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _vendor.payments.length,
                        itemBuilder: (context, index) {
                          final pay = _vendor.payments[index];
                          final dateStr = DateHelper.formatDate(pay.paymentDate.toIso8601String());
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.green.shade100,
                                child: Icon(Icons.payments_outlined, color: Colors.green.shade800, size: 18),
                              ),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '₹${pay.amount.toStringAsFixed(2)}',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade800, fontSize: 15),
                                  ),
                                  StatusBadge(
                                    label: pay.paymentMethod.toUpperCase(),
                                    backgroundColor: Colors.green.shade100,
                                    textColor: Colors.green.shade800,
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Date: $dateStr',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                    ),
                                    if (pay.notes != null && pay.notes!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          pay.notes!,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    const Text('Purchase History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary)),
                    const SizedBox(height: 8),

                    if (_purchases.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: Text('No purchase history recorded for this vendor.', style: TextStyle(color: AppColors.textMuted))),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _purchases.length,
                        itemBuilder: (context, index) {
                          final p = _purchases[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 1,
                            child: ListTile(
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('#${p.purchaseNumber}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  _buildStatusBadge(p.paymentStatus),
                                ],
                              ),
                              subtitle: Text('Date: ${DateHelper.formatDate(p.purchaseDate.toIso8601String())}     Total: \u20B9${p.grandTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              trailing: Text('Due: \u20B9${p.outstandingAmount.toStringAsFixed(2)}', style: TextStyle(color: p.outstandingAmount > 0 ? AppColors.error : AppColors.success, fontWeight: FontWeight.bold, fontSize: 12)),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => PurchaseDetailsScreen(purchase: p)),
                                );
                              },
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
