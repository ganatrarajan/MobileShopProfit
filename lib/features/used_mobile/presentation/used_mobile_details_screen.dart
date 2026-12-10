import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/services/profit_visibility_service.dart';
import '../../../../core/storage/auth_storage.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_feedback.dart';
import '../../../../core/utils/date_helper.dart';
import '../../../../core/utils/whatsapp_helper.dart';
import '../../../../core/widgets/whatsapp_icon.dart';
import '../data/used_mobile_repository.dart';
import '../models/used_mobile.dart';
import '../../settings/presentation/widgets/security_pin_dialogs.dart';
import 'buy_used_mobile_screen.dart';
import 'used_mobile_pdf_screen.dart';
import 'widgets/add_repair_expense_modal.dart';
import 'widgets/sell_used_mobile_modal.dart';
import 'widgets/collect_used_mobile_payment_dialog.dart';

class UsedMobileDetailsScreen extends StatefulWidget {
  final UsedMobile mobile;

  const UsedMobileDetailsScreen({super.key, required this.mobile});

  @override
  State<UsedMobileDetailsScreen> createState() => _UsedMobileDetailsScreenState();
}

class _UsedMobileDetailsScreenState extends State<UsedMobileDetailsScreen> {
  late UsedMobile _mobile;
  final UsedMobileRepository _repo = UsedMobileRepository();
  bool _isLoading = false;
  bool _isOwner = true;

  @override
  void initState() {
    super.initState();
    _isOwner = ProfitVisibilityService().isOwner;
    AuthStorage().isOwner().then((val) {
      if (mounted && _isOwner != val) setState(() => _isOwner = val);
    });
    _mobile = widget.mobile;
    _refreshDetails();
  }

  Future<void> _refreshDetails() async {
    final updated = await _repo.getDetails(_mobile.id);
    if (updated != null && mounted) {
      setState(() => _mobile = updated);
    }
  }

  Future<void> _deleteMobile() async {
    if (_mobile.isSold) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const Text(
                    'Delete Options',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_mobile.deviceDisplayName} is marked SOLD. Choose what you want to remove:',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    onTap: () => Navigator.pop(ctx, 'sale_only'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.orange.shade200),
                    ),
                    tileColor: Colors.orange.shade50,
                    leading: CircleAvatar(
                      backgroundColor: Colors.orange.shade100,
                      child: Icon(Icons.undo_rounded, color: Colors.orange.shade800),
                    ),
                    title: const Text(
                      'Delete Sale Only (Return to Stock)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Keeps purchase entry; removes sale, profit & payments.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    onTap: () => Navigator.pop(ctx, 'full'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.red.shade200),
                    ),
                    tileColor: Colors.red.shade50,
                    leading: CircleAvatar(
                      backgroundColor: Colors.red.shade100,
                      child: Icon(Icons.delete_forever_rounded, color: Colors.red.shade700),
                    ),
                    title: Text(
                      'Delete Full Entry (Purchase + Sale)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.red.shade800),
                    ),
                    subtitle: const Text(
                      'Permanently removes both purchase and sale records.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (choice == null || !mounted) return;

      if (choice == 'sale_only') {
        UsedMobile? updatedMobile;
        final pin = await SecurityPinPromptDialog.show(
          context,
          title: 'Delete Sale & Return to Stock',
          message: 'Remove sale for ${_mobile.deviceDisplayName} (Sale Profit ₹${(_mobile.profit ?? 0).toStringAsFixed(2)}) and keep purchase record?\n\nEnter your 4-digit Security PIN to confirm.',
          confirmLabel: 'Delete Sale Only',
          isDanger: true,
          onConfirmAction: (enteredPin) async {
            final res = await _repo.deleteUsedMobileSale(
              _mobile.id,
              securityPin: enteredPin,
            );
            if (res.success && res.data != null) {
              updatedMobile = res.data;
            }
            return res;
          },
        );

        if (pin != null && updatedMobile != null && mounted) {
          setState(() => _mobile = updatedMobile!);
          AppFeedback.showSuccess(
            context,
            title: 'Sale Deleted',
            message: '${_mobile.deviceDisplayName} returned to In Stock.',
          );
        }
        return;
      }
    }

    final soldNote = _mobile.isSold
        ? '\n\nThis phone is marked SOLD — its sale, profit (₹${(_mobile.profit ?? 0).toStringAsFixed(2)}), and payment records will also be removed from reports.'
        : '';

    final pin = await SecurityPinPromptDialog.show(
      context,
      title: 'Delete Used Mobile',
      message: 'Delete ${_mobile.deviceDisplayName} (#${_mobile.purchaseRefNumber})?$soldNote\n\nEnter your 4-digit Security PIN to confirm.',
      confirmLabel: 'Delete Permanently',
      isDanger: true,
      onConfirmAction: (enteredPin) => _repo.deleteUsedMobile(
        _mobile.id,
        securityPin: enteredPin,
      ),
    );

    if (pin != null && mounted) {
      AppFeedback.showSuccess(
        context,
        title: 'Device Deleted',
        message: '${_mobile.deviceDisplayName} removed and profit/reports updated.',
      );
      Navigator.pop(context, true);
    }
  }

  void _showFullImageDialog(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(imageUrl, fit: BoxFit.contain),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSold = _mobile.isSold;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _mobile.purchaseRefNumber,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white),
        ),
        backgroundColor: AppColors.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          const ProfitVisibilityToggle(),
          if (!_mobile.isSold)
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Colors.white),
              tooltip: 'Edit Details',
              onPressed: () async {
                final result = await Navigator.push<UsedMobile>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BuyUsedMobileScreen(mobileToEdit: _mobile),
                  ),
                );
                if (result != null) {
                  setState(() => _mobile = result);
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            tooltip: 'Delete Entry',
            onPressed: _deleteMobile,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refreshDetails,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Banner with Device Info & Status
                    _buildDeviceHeader(isDark),

                    const SizedBox(height: 16),

                    // Financial Summary & Profit Card
                    _buildFinancialCard(isDark),

                    const SizedBox(height: 16),

                    // Quick Action Buttons
                    _buildQuickActionButtons(context),

                    const SizedBox(height: 16),

                    // Specifications & IMEI Card
                    _buildDeviceSpecsCard(isDark),

                    const SizedBox(height: 16),

                    // Seller Verification & Police Compliance Card
                    _buildSellerCard(isDark),

                    if (isSold) ...[
                      const SizedBox(height: 16),
                      // Buyer & Warranty Card
                      // Buyer & Sale Card
                      _buildBuyerCard(isDark),
                      const SizedBox(height: 16),
                      // Separate Warranty Card (Editable with Security PIN)
                      _buildWarrantyCard(isDark),
                    ],

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: !isSold
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10, offset: const Offset(0, -3)),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: Colors.orange.shade700),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: Icon(Icons.build_rounded, size: 18, color: Colors.orange.shade700),
                      label: Text(
                        'Repair Cost',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade700),
                      ),
                      onPressed: () {
                        AddRepairExpenseModal.show(context, _mobile, onExpenseAdded: _refreshDetails);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 20),
                      label: const Text('Sell This Mobile', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      onPressed: () {
                        SellUsedMobileModal.show(context, _mobile, onSaleComplete: _refreshDetails);
                      },
                    ),
                  ),
                ],
              ),
            )
          : (_mobile.hasDue
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : Colors.white,
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10, offset: const Offset(0, -3)),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber.shade800,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.payments_rounded, size: 20),
                    label: Text(
                      'Collect Due Payment (₹${_mobile.effectiveAmountDue.toStringAsFixed(0)})',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    onPressed: () {
                      CollectUsedMobilePaymentDialog.show(context, mobile: _mobile, onPaymentRecorded: _refreshDetails);
                    },
                  ),
                )
              : null),
    );
  }

  Widget _buildDeviceHeader(bool isDark) {
    final isSold = _mobile.isSold;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isSold ? AppColors.accent.withOpacity(0.15) : AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isSold ? 'SOLD (#${_mobile.saleInvoiceNumber})' : 'IN STOCK',
                  style: TextStyle(
                    color: isSold ? AppColors.accent : AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Purchased ${DateHelper.formatDate(_mobile.purchaseDate.toIso8601String())}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _mobile.deviceDisplayName,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, size: 16, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text(
                _mobile.imei1.isNotEmpty ? 'IMEI: ${_mobile.imei1}' : 'IMEI: Not recorded',
                style: const TextStyle(fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (_mobile.imei1.isNotEmpty)
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _mobile.imei1));
                    AppFeedback.showSuccess(
                      context,
                      title: '📋 Copied',
                      message: 'IMEI copied to clipboard: ${_mobile.imei1}',
                      duration: const Duration(seconds: 2),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 16, color: AppColors.primary),
                  ),
                ),
            ],
          ),
          if (_mobile.serialNumber != null && _mobile.serialNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.tag_rounded, size: 16, color: AppColors.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Serial No: ${_mobile.serialNumber}',
                    style: const TextStyle(fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.w600),
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _mobile.serialNumber!));
                    AppFeedback.showSuccess(
                      context,
                      title: '📋 Copied',
                      message: 'Serial No. copied to clipboard: ${_mobile.serialNumber}',
                      duration: const Duration(seconds: 2),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(Icons.copy_rounded, size: 16, color: AppColors.primary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFinancialCard(bool isDark) {
    final isSold = _mobile.isSold;
    final profit = _mobile.profit ?? 0.0;
    final roi = _mobile.profitPercentage;

    if (!_isOwner) {
      final hasExpectedSell = !isSold && _mobile.expectedSellingPrice != null && _mobile.expectedSellingPrice! > 0;
      if (!isSold && !hasExpectedSell) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isSold ? 'Sale Information' : 'Selling Price',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (isSold)
                  Expanded(child: _metricItem('Sold Price', _mobile.sellingPrice ?? 0.0, AppColors.textPrimary, isBold: true))
                else if (hasExpectedSell)
                  Expanded(child: _metricItem('Expected Sell Price', _mobile.expectedSellingPrice!, Colors.green.shade700, isBold: true)),
                if (isSold && _mobile.hasSaleTax)
                  Expanded(
                    child: _metricItem(
                      'Sale Tax (${_mobile.taxRate.toStringAsFixed(0)}%)',
                      _mobile.taxAmount,
                      Colors.green,
                      isBold: true,
                    ),
                  ),
              ],
            ),
            if (_mobile.hasSaleTax) ...[
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _mobile.isInterState
                        ? 'IGST: ₹${_mobile.igstAmount.toStringAsFixed(2)}'
                        : 'CGST: ₹${_mobile.cgstAmount.toStringAsFixed(2)} | SGST: ₹${_mobile.sgstAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                  if (_mobile.taxType == 'exclusive')
                    Text(
                      'Total Billed: ₹${((_mobile.sellingPrice ?? 0.0) + _mobile.taxAmount).toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.primary),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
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
                child: Text(
                  'Financial & Profit Breakdown',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSold) ...[
                const SizedBox(width: 8),
                ValueListenableBuilder<bool>(
                  valueListenable: ProfitVisibilityService().isHiddenNotifier,
                  builder: (context, isHidden, _) {
                    if (isHidden) return const SizedBox.shrink();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: profit >= 0 ? AppColors.accentLight : AppColors.errorLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        profit >= 0 ? '+${roi.toStringAsFixed(1)}% ROI' : '${roi.toStringAsFixed(1)}% Loss',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: profit >= 0 ? Colors.green.shade900 : Colors.red.shade900,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _metricItem('Purchase Cost', _mobile.purchasePrice, Colors.blueGrey, isProfit: true)),
              Expanded(child: _metricItem('Repair Expense', _mobile.repairCost, Colors.orange, isProfit: true)),
              Expanded(child: _metricItem('Total Invested', _mobile.totalCost, AppColors.primary, isBold: true, isProfit: true)),
            ],
          ),
          if (!isSold && _mobile.expectedSellingPrice != null && _mobile.expectedSellingPrice! > 0) ...[
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: _metricItem(
                    'Expected Sell Price',
                    _mobile.expectedSellingPrice!,
                    Colors.green.shade700,
                    isBold: true,
                  ),
                ),
              ],
            ),
          ],
          if (isSold) ...[
            const Divider(height: 24),
            Row(
              children: [
                Expanded(child: _metricItem('Sold Price', _mobile.sellingPrice ?? 0.0, AppColors.textPrimary, isBold: true)),
                Expanded(
                  child: _metricItem(
                    profit >= 0 ? 'Net Profit Earned' : 'Loss on Deal',
                    profit.abs(),
                    profit >= 0 ? AppColors.accent : AppColors.error,
                    isBold: true,
                    prefix: profit >= 0 ? '+₹' : '-₹',
                    isProfit: true,
                  ),
                ),
              ],
            ),
          ],
          if (_mobile.hasPurchaseTax || (isSold && _mobile.hasSaleTax)) ...[
            const Divider(height: 20),
            if (_mobile.hasPurchaseTax) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.receipt_long_rounded, size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Purchase GST (${_mobile.purchaseTaxRate.toStringAsFixed(0)}% ${_mobile.purchaseTaxType == "inclusive" ? "Incl." : "Excl."})',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  Text(
                    '₹${_mobile.purchaseTaxAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _mobile.purchaseIsInterState
                    ? 'IGST: ₹${_mobile.purchaseIgstAmount.toStringAsFixed(2)}'
                    : 'CGST: ₹${_mobile.purchaseCgstAmount.toStringAsFixed(2)} | SGST: ₹${_mobile.purchaseSgstAmount.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
              ),
              if (isSold && _mobile.hasSaleTax) const SizedBox(height: 6),
            ],
            if (isSold && _mobile.hasSaleTax) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.receipt_rounded, size: 14, color: Colors.green),
                      const SizedBox(width: 4),
                      Text(
                        'Sale GST (${_mobile.taxRate.toStringAsFixed(0)}% ${_mobile.taxType == "inclusive" ? "Incl." : "Excl."})',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  Text(
                    '₹${_mobile.taxAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.green),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _mobile.isInterState
                        ? 'IGST: ₹${_mobile.igstAmount.toStringAsFixed(2)}'
                        : 'CGST: ₹${_mobile.cgstAmount.toStringAsFixed(2)} | SGST: ₹${_mobile.sgstAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                  if (_mobile.taxType == 'exclusive')
                    Text(
                      'Total Billed: ₹${((_mobile.sellingPrice ?? 0.0) + _mobile.taxAmount).toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.primary),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _metricItem(String label, double amount, Color color, {bool isBold = false, String prefix = '₹', bool isProfit = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        const SizedBox(height: 3),
        if (isProfit)
          ProfitText(
            amount: amount,
            prefix: prefix,
            decimals: 0,
            style: TextStyle(
              fontSize: isBold ? 16 : 14,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.bold,
              color: color,
            ),
          )
        else
          Text(
            '$prefix${amount.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: isBold ? 16 : 14,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.bold,
              color: color,
            ),
          ),
      ],
    );
  }

  Widget _buildQuickActionButtons(BuildContext context) {
    final isSold = _mobile.isSold;

    if (!isSold) {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text(
                'Purchase Agreement PDF',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () {
                UsedMobilePdfScreen.show(context, _mobile, UsedMobilePdfType.purchaseAgreement);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const WhatsAppIcon(size: 18, color: Colors.white),
              label: const Text(
                'WhatsApp to Seller',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () {
                WhatsAppHelper.sendUsedMobilePurchaseWhatsAppMessage(context, _mobile);
              },
            ),
          ),
        ],
      );
    }

    // When SOLD: Show dedicated Buyer documents & Seller documents
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.print_rounded, size: 16, color: AppColors.primary),
              SizedBox(width: 6),
              Text(
                'Invoices & WhatsApp Slips',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Buyer Actions Row
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: const Text(
                    'Buyer Invoice PDF',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () {
                    UsedMobilePdfScreen.show(context, _mobile, UsedMobilePdfType.saleInvoice);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const WhatsAppIcon(size: 16, color: Colors.white),
                  label: const Text(
                    'WhatsApp to Buyer',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () {
                    WhatsAppHelper.sendUsedMobileSaleWhatsAppMessage(context, _mobile);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Seller Actions Row
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 16, color: AppColors.primary),
                  label: const Text(
                    'Seller Agreement PDF',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () {
                    UsedMobilePdfScreen.show(context, _mobile, UsedMobilePdfType.purchaseAgreement);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const WhatsAppIcon(size: 16),
                  label: const Text(
                    'WhatsApp to Seller',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () {
                    WhatsAppHelper.sendUsedMobilePurchaseWhatsAppMessage(context, _mobile);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceSpecsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Device Condition & Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          const SizedBox(height: 12),
          _detailRow('Device Type', _mobile.deviceType.toUpperCase()),
          _detailRow('Condition', _mobile.conditionLabel),
          if (_mobile.conditionNotes != null && _mobile.conditionNotes!.isNotEmpty)
            _detailRow('Faults / Notes', _mobile.conditionNotes!),
          if (_mobile.color != null) _detailRow('Color', _mobile.color!),
          if (_mobile.ram != null || _mobile.storage != null)
            _detailRow('Configuration', '${_mobile.ram ?? ''} / ${_mobile.storage ?? ''}'),
          if (_mobile.batteryHealth != null) _detailRow('Battery Health', _mobile.batteryHealth!),
          if (_mobile.imei1.isNotEmpty) _detailRow('Primary IMEI 1', _mobile.imei1),
          if (_mobile.imei2 != null && _mobile.imei2!.isNotEmpty) _detailRow('Secondary IMEI 2', _mobile.imei2!),
          if (_mobile.serialNumber != null && _mobile.serialNumber!.trim().isNotEmpty)
            _detailRow('Serial No.', _mobile.serialNumber!),
          if (_mobile.accessoriesIncluded.isNotEmpty)
            _detailRow('Accessories Handed', _mobile.accessoriesIncluded.join(', ')),
          if (_mobile.repairDetails != null && _mobile.repairDetails!.isNotEmpty)
            _detailRow('Repair Logged', '${_mobile.repairDetails} (₹${_mobile.repairCost.toStringAsFixed(0)})'),
        ],
      ),
    );
  }

  Widget _buildSellerCard(bool isDark) {
    final hasFront = _mobile.idProofImagePath != null && _mobile.idProofImagePath!.isNotEmpty;
    final hasBack = _mobile.idProofBackImagePath != null && _mobile.idProofBackImagePath!.isNotEmpty;
    final hasBill = _mobile.originalBillPhotoPath != null && _mobile.originalBillPhotoPath!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Seller Verification (Original Owner)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const WhatsAppIcon(size: 18),
                    tooltip: 'WhatsApp Seller',
                    onPressed: () => WhatsAppHelper.sendUsedMobilePurchaseWhatsAppMessage(context, _mobile),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(Icons.phone_rounded, color: AppColors.accent, size: 20),
                    tooltip: 'Call Seller',
                    onPressed: () => launchUrl(Uri.parse('tel:${_mobile.sellerPhone}')),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          _detailRow('Seller Name', _mobile.sellerName),
          _detailRow('Mobile Number', _mobile.sellerPhone),
          if (_mobile.sellerAddress != null && _mobile.sellerAddress!.isNotEmpty)
            _detailRow('Address', _mobile.sellerAddress!),
          _detailRow(
            'Govt ID Proof',
            (_mobile.idProofNumber != null && _mobile.idProofNumber!.isNotEmpty)
                ? '${_mobile.idProofType ?? 'ID'}: ${_mobile.idProofNumber}'
                : 'Not Provided',
          ),
          if (hasFront || hasBack) ...[
            const SizedBox(height: 12),
            const Text(
              'Govt ID Document Proof Photos (Tap to Zoom):',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (hasFront)
                  Expanded(
                    child: _buildDocPhotoThumb(
                      title: 'Front Side (Photo & ID)',
                      imageUrl: _mobile.idProofImagePath!,
                      isDark: isDark,
                    ),
                  ),
                if (hasFront && hasBack) const SizedBox(width: 10),
                if (hasBack)
                  Expanded(
                    child: _buildDocPhotoThumb(
                      title: 'Back Side (Address)',
                      imageUrl: _mobile.idProofBackImagePath!,
                      isDark: isDark,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (hasBill) ...[
            const SizedBox(height: 8),
            const Text(
              'Original Phone Bill (Tap to Zoom):',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 8),
            _buildDocPhotoThumb(
              title: 'Original Bill',
              imageUrl: _mobile.originalBillPhotoPath!,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
          ],
          _detailRow('Payment Mode', _mobile.paymentMode),
          if (_mobile.purchasePaymentNote != null && _mobile.purchasePaymentNote!.isNotEmpty)
            _detailRow('Payment Note', _mobile.purchasePaymentNote!),
          if (_mobile.purchaseNotes != null && _mobile.purchaseNotes!.isNotEmpty)
            _detailRow('Purchase Notes', _mobile.purchaseNotes!),
        ],
      ),
    );
  }

  Widget _buildDocPhotoThumb({
    required String title,
    required String imageUrl,
    required bool isDark,
  }) {
    return InkWell(
      onTap: () => _showFullImageDialog(context, imageUrl),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
              child: SizedBox(
                height: 105,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Center(
                    child: Icon(Icons.broken_image_rounded, color: Colors.grey, size: 28),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkBackground : AppColors.inputFill,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(9)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.zoom_in_rounded, size: 14, color: AppColors.primary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

  Widget _buildBuyerCard(bool isDark) {
    Color badgeBg;
    Color badgeText;
    String statusLabel;
    if (_mobile.isPaid) {
      badgeBg = Colors.green.withOpacity(0.12);
      badgeText = Colors.green.shade700;
      statusLabel = 'PAID IN FULL';
    } else if (_mobile.isPartiallyPaid) {
      badgeBg = Colors.amber.withOpacity(0.15);
      badgeText = Colors.amber.shade900;
      statusLabel = 'PARTIALLY PAID';
    } else {
      badgeBg = Colors.red.withOpacity(0.12);
      badgeText = Colors.red.shade700;
      statusLabel = 'PAYMENT DUE';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Buyer & Sale Information',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: badgeText),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_mobile.buyerPhone != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const WhatsAppIcon(size: 18),
                      tooltip: 'WhatsApp Buyer',
                      onPressed: () => WhatsAppHelper.sendUsedMobileSaleWhatsAppMessage(context, _mobile),
                    ),
                    const SizedBox(width: 10),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.phone_rounded, color: AppColors.accent, size: 20),
                      tooltip: 'Call Buyer',
                      onPressed: () => launchUrl(Uri.parse('tel:${_mobile.buyerPhone}')),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          _detailRow('Buyer Name', _mobile.buyerName ?? 'Customer'),
          if (_mobile.buyerPhone != null) _detailRow('Mobile Number', _mobile.buyerPhone!),
          if (_mobile.buyerAddress != null) _detailRow('Address', _mobile.buyerAddress!),
          if (_mobile.saleDate != null)
            _detailRow('Sale Date', DateHelper.formatDate(_mobile.saleDate!.toIso8601String())),
          _detailRow('Sale Price', '₹${_mobile.effectiveSellingPrice.toStringAsFixed(2)}'),
          _detailRow('Amount Paid', '₹${_mobile.effectiveAmountPaid.toStringAsFixed(2)}'),
          if (_mobile.hasDue) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 120,
                    child: Text(
                      'Balance Due',
                      style: TextStyle(fontSize: 12, color: AppColors.error, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '₹${_mobile.effectiveAmountDue.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.error),
                        ),
                        InkWell(
                          onTap: () {
                            CollectUsedMobilePaymentDialog.show(context, mobile: _mobile, onPaymentRecorded: _refreshDetails);
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_circle_outline, size: 13, color: Colors.white),
                                SizedBox(width: 4),
                                Text(
                                  'Collect',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          _detailRow('Payment Mode', _mobile.salePaymentMode ?? 'Cash'),
          if (_mobile.saleNotes != null && _mobile.saleNotes!.isNotEmpty)
            _detailRow('Sale Notes', _mobile.saleNotes!),

          // Payment Installments History
          if (_mobile.payments.isNotEmpty) ...[
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Payment History',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
                Text(
                  '${_mobile.payments.length} receipt${_mobile.payments.length > 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _mobile.payments.length,
              separatorBuilder: (_, __) => const Divider(height: 12),
              itemBuilder: (ctx, i) {
                final p = _mobile.payments[i];
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateHelper.formatDate(p.paymentDate.toIso8601String()),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${p.paymentMode}${p.notes != null && p.notes!.isNotEmpty ? ' • ${p.notes}' : ''}',
                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '+₹${p.amount.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.green),
                    ),
                    IconButton(
                      padding: const EdgeInsets.only(left: 4),
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.edit_note_rounded, size: 19, color: AppColors.primary),
                      tooltip: 'Edit Payment Note',
                      onPressed: () => _editPaymentNote(p),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _editPaymentNote(UsedMobilePayment payment) async {
    final controller = TextEditingController(text: payment.notes ?? '');
    final saved = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Payment Note', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'e.g., UPI ref, GPay/PhonePe note...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null) return;

    final res = await _repo.updatePaymentNote(
      mobileId: _mobile.id,
      paymentId: payment.id,
      notes: saved,
    );
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() => _mobile = res.data!);
      AppFeedback.showSuccess(context, title: 'Updated', message: 'Payment note updated.');
    } else {
      AppFeedback.showError(context, title: 'Error', error: res.message);
    }
  }

  Widget _buildWarrantyCard(bool isDark) {
    final warrantyDays = _mobile.warrantyDays ?? 0;
    final hasWarranty = warrantyDays > 0;
    final expiryDate = (hasWarranty && _mobile.saleDate != null)
        ? _mobile.saleDate!.add(Duration(days: warrantyDays))
        : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasWarranty
              ? AppColors.accent.withOpacity(0.35)
              : Colors.red.withOpacity(0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasWarranty ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                          size: 18,
                          color: hasWarranty ? AppColors.accent : Colors.red,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Testing Warranty',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: hasWarranty
                            ? AppColors.accent.withOpacity(0.12)
                            : Colors.red.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        hasWarranty ? '$warrantyDays DAYS COVERED' : 'NO WARRANTY',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: hasWarranty ? AppColors.accent : Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _showWarrantyBottomSheet,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primary.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasWarranty ? Icons.edit_rounded : Icons.add_circle_outline_rounded,
                        size: 14,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasWarranty ? 'Edit' : 'Add Warranty',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (hasWarranty) ...[
            _detailRow('Coverage', '$warrantyDays Days Testing Warranty'),
            if (expiryDate != null)
              _detailRow('Valid Till', DateHelper.formatDate(expiryDate.toIso8601String())),
            if (_mobile.warrantyTerms != null && _mobile.warrantyTerms!.trim().isNotEmpty)
              _detailRow('Warranty Terms', _mobile.warrantyTerms!.trim()),
          ] else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.05),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withOpacity(0.18)),
              ),
              child: const Text(
                'Sold without testing warranty. Tap "Add Warranty" (Security PIN required) to add coverage.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.35),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showWarrantyBottomSheet() async {
    final existingDays = _mobile.warrantyDays ?? 0;
    final daysController = TextEditingController(text: existingDays > 0 ? existingDays.toString() : '7');
    final termsController = TextEditingController(
      text: _mobile.warrantyTerms ?? '',
    );
    const presets = [0, 7, 15, 30, 60, 90, 180, 365];

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
          final currentDays = int.tryParse(daysController.text.trim()) ?? 0;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: AppColors.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.verified_user_rounded, color: AppColors.primary, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              existingDays > 0 ? 'Edit Testing Warranty' : 'Add Testing Warranty',
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Quick Select Days',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: presets.map((d) {
                          final selected = currentDays == d;
                          return ChoiceChip(
                            label: Text(
                              d == 0 ? 'No Warranty' : '$d Days',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                color: selected ? Colors.white : null,
                              ),
                            ),
                            selected: selected,
                            selectedColor: d == 0 ? Colors.red.shade600 : AppColors.primary,
                            onSelected: (_) {
                              setSheetState(() {
                                daysController.text = d.toString();
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: daysController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Warranty Days (0 = No Warranty) *',
                          hintText: 'e.g., 0, 7, 15, 30',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onChanged: (_) => setSheetState(() {}),
                      ),
                      if (currentDays > 0) ...[
                        const SizedBox(height: 14),
                        TextField(
                          controller: termsController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'Warranty Terms (Optional)',
                            hintText: 'e.g., No physical/liquid damage covered',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                final parsed = int.tryParse(daysController.text.trim());
                                if (parsed == null || parsed < 0) {
                                  AppFeedback.showError(
                                    sheetCtx,
                                    title: 'Invalid Days',
                                    error: 'Enter 0 or a valid number of days.',
                                  );
                                  return;
                                }
                                Navigator.pop(ctx, true);
                              },
                              icon: const Icon(Icons.lock_outline_rounded, size: 17),
                              label: const Text('Save Warranty', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    final days = int.tryParse(daysController.text.trim()) ?? 0;
    final terms = termsController.text.trim();
    Future.delayed(const Duration(milliseconds: 400), () {
      daysController.dispose();
      termsController.dispose();
    });

    if (confirmed != true || !mounted) return;

    UsedMobile? updatedMobile;
    final pin = await SecurityPinPromptDialog.show(
      context,
      title: existingDays > 0 ? 'Edit Warranty' : 'Add Warranty',
      message: days > 0
          ? 'Enter your 4-digit Security PIN to set $days-day testing warranty.'
          : 'Enter your 4-digit Security PIN to set warranty to No Warranty.',
      confirmLabel: 'Confirm & Save',
      onConfirmAction: (enteredPin) async {
        final res = await _repo.addWarranty(
          id: _mobile.id,
          warrantyDays: days,
          warrantyTerms: days > 0 && terms.isNotEmpty ? terms : null,
          securityPin: enteredPin,
        );
        if (res.success && res.data != null) {
          updatedMobile = res.data;
        }
        return res;
      },
    );

    if (pin != null && updatedMobile != null && mounted) {
      setState(() => _mobile = updatedMobile!);
      AppFeedback.showSuccess(
        context,
        title: 'Warranty Updated',
        message: days > 0 ? '$days-day testing warranty saved.' : 'Updated to No Warranty.',
      );
    }
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
