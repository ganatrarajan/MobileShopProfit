import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_searchable_bottom_sheet.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/payment_due_date_picker_field.dart';
import '../data/repair_repository.dart';
import '../models/repair.dart';

class CollectRepairPaymentDialog extends StatefulWidget {
  final Repair repair;
  const CollectRepairPaymentDialog({super.key, required this.repair});

  static Future<dynamic> show(BuildContext context, {required Repair repair}) {
    return showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: CollectRepairPaymentDialog(repair: repair),
      ),
    );
  }

  @override
  State<CollectRepairPaymentDialog> createState() => _CollectRepairPaymentDialogState();
}

class _CollectRepairPaymentDialogState extends State<CollectRepairPaymentDialog> {
  final _repairRepository = RepairRepository();
  late TextEditingController _amountController;
  final _notesController = TextEditingController();
  String _paymentMethod = 'cash';
  String? _paymentDueDate;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(text: widget.repair.amountDue.toStringAsFixed(2));
    _paymentDueDate = widget.repair.paymentDueDate;
    _amountController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submitPayment() async {
    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (amount <= 0) {
      setState(() => _errorMessage = 'Please enter a valid payment amount.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final hasRemainingAfter = (widget.repair.amountDue - amount) > 0.01;
      final res = await _repairRepository.collectPayment(
        repairId: widget.repair.id,
        amount: amount,
        paymentMethod: _paymentMethod,
        notes: _notesController.text.trim(),
        paymentDueDate: hasRemainingAfter ? _paymentDueDate : null,
      );

      if (mounted) {
        if (res.success) {
          Navigator.pop(context, res.data ?? true);
        } else {
          setState(() {
            _errorMessage = res.message;
            _isSubmitting = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.add_card_rounded, color: Colors.green.shade700, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Collect Repair Payment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('${widget.repair.jobNumber} - Due: ₹${widget.repair.amountDue.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: Colors.grey),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(6)),
              child: Text(_errorMessage!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: CustomTextField(
                  label: 'Amount (₹)',
                  hint: '0.00',
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _amountController.text = widget.repair.amountDue.toStringAsFixed(2);
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLight,
                  foregroundColor: AppColors.accent,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                child: const Text('Full Due', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          InkWell(
            onTap: () async {
              final methodMap = {
                'Cash': 'cash',
                'UPI / PhonePe / GPay': 'upi',
                'Credit / Debit Card': 'card',
                'Bank Transfer': 'bank_transfer',
                'Other': 'other',
              };
              final currentLabel = methodMap.entries.firstWhere((e) => e.value == _paymentMethod, orElse: () => const MapEntry('Cash', 'cash')).key;

              final selected = await AppSearchableBottomSheet.show(
                context,
                title: 'Select Payment Method',
                options: ['Cash', 'UPI / PhonePe / GPay', 'Credit / Debit Card', 'Bank Transfer', 'Other'],
                selectedValues: [currentLabel],
                searchHint: 'Search payment method...',
              );
              if (selected != null && selected is String && methodMap.containsKey(selected)) {
                setState(() => _paymentMethod = methodMap[selected]!);
              }
            },
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                prefixIcon: const Icon(Icons.payments_rounded, color: AppColors.primary, size: 20),
                suffixIcon: const Icon(Icons.arrow_drop_down_rounded, size: 28, color: AppColors.primary),
              ),
              child: Text(
                _paymentMethod == 'upi'
                    ? 'UPI / PhonePe / GPay'
                    : _paymentMethod == 'card'
                        ? 'Credit / Debit Card'
                        : _paymentMethod == 'bank_transfer'
                            ? 'Bank Transfer'
                            : _paymentMethod == 'other'
                                ? 'Other'
                                : 'Cash',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ),
          ),
          const SizedBox(height: 12),
          CustomTextField(
            label: 'Notes (Optional)',
            hint: 'Payment note or transaction ID',
            controller: _notesController,
          ),
          if (((double.tryParse(_amountController.text.trim()) ?? 0.0) < widget.repair.amountDue - 0.01)) ...[
            const SizedBox(height: 12),
            PaymentDueDatePickerField(
              selectedDate: _paymentDueDate,
              onChanged: (val) => setState(() => _paymentDueDate = val),
              label: 'Next Due Date for Remaining Balance (Optional)',
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submitPayment,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSubmitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Record Payment Now', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    ),
  ),
);
  }
}
