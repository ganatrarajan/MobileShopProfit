import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_feedback.dart';
import '../../../../core/utils/date_helper.dart';
import '../../../../core/widgets/payment_due_date_picker_field.dart';
import '../../../repair/data/repair_repository.dart';
import '../../../repair/presentation/collect_repair_payment_dialog.dart';
import '../../../repair/presentation/repair_details_screen.dart';
import '../../../sales/data/sale_repository.dart';
import '../../../sales/presentation/collect_payment_dialog.dart';
import '../../../sales/presentation/sale_details_screen.dart';
import '../../models/dashboard_data.dart';

class PaymentRemindersBanner extends StatelessWidget {
  final List<PaymentReminderItem> reminders;
  final VoidCallback onUpdated;

  const PaymentRemindersBanner({
    super.key,
    required this.reminders,
    required this.onUpdated,
  });

  @override
  Widget build(BuildContext context) {
    if (reminders.isEmpty) return const SizedBox.shrink();

    final overdueCount = reminders.where((r) => r.urgency == 'overdue').length;
    final todayCount = reminders.where((r) => r.urgency == 'today').length;
    final tomorrowCount = reminders.where((r) => r.urgency == 'tomorrow').length;
    final totalDue = reminders.fold<double>(0.0, (sum, r) => sum + r.amountDue);

    final isUrgent = overdueCount > 0 || todayCount > 0;
    final accentColor = isUrgent ? Colors.red.shade700 : Colors.amber.shade800;
    final bgColor = isUrgent ? Colors.red.shade50 : Colors.amber.shade50;
    final borderColor = isUrgent ? Colors.red.shade200 : Colors.amber.shade300;

    final parts = <String>[];
    if (overdueCount > 0) parts.add('$overdueCount Overdue');
    if (todayCount > 0) parts.add('$todayCount Due Today');
    if (tomorrowCount > 0) parts.add('$tomorrowCount Due Tomorrow');

    final single = reminders.length == 1 ? reminders.first : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: () => _openRemindersSheet(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: accentColor.withOpacity(0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isUrgent ? Icons.notifications_active_rounded : Icons.schedule_rounded,
                  color: accentColor,
                  size: 22,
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
                            isUrgent ? 'Payment Collection Alert' : 'Upcoming Due Tomorrow',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '₹${totalDue.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      single != null
                          ? '${single.customerName} (${single.referenceNumber}) • ${_urgencyText(single)}'
                          : parts.join(' • '),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      single != null
                          ? 'Tap to open ${single.type == 'sale' ? 'Sale' : 'Repair'}, collect or update date'
                          : 'Tap to view all ${reminders.length} customers, collect or update dates',
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }

  static String _urgencyText(PaymentReminderItem item) {
    if (item.urgency == 'overdue') {
      final days = item.daysDiff.abs();
      return days == 1 ? 'Overdue by 1 day' : 'Overdue by $days days';
    }
    if (item.urgency == 'today') return 'Due Today';
    return 'Due Tomorrow';
  }

  Future<void> _openRemindersSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: reminders.length > 2 ? 0.72 : 0.48,
          minChildSize: 0.35,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollController) {
            final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.notifications_active_rounded, color: Colors.red.shade700, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Due Payment Reminders',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${reminders.length} pending ${reminders.length == 1 ? 'reminder' : 'reminders'} across Sales & Repairs',
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: reminders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, idx) => _buildReminderCard(context, sheetCtx, reminders[idx], isDark),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReminderCard(
    BuildContext rootCtx,
    BuildContext sheetCtx,
    PaymentReminderItem item,
    bool isDark,
  ) {
    final isOverdue = item.urgency == 'overdue';
    final isToday = item.urgency == 'today';
    final badgeColor = isOverdue
        ? Colors.red.shade700
        : (isToday ? Colors.orange.shade800 : Colors.blue.shade700);
    final isSale = item.type == 'sale';

    return InkWell(
      onTap: () => _navigateToItem(rootCtx, sheetCtx, item),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkBackground : AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: badgeColor.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isSale ? Colors.teal : AppColors.primary).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isSale ? 'SALE' : 'REPAIR',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: isSale ? Colors.teal.shade700 : AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _urgencyText(item).toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: badgeColor),
                  ),
                ),
                const Spacer(),
                Text(
                  '₹${item.amountDue.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: badgeColor),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.customerName,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              [
                item.referenceNumber,
                if (item.deviceName != null && item.deviceName!.isNotEmpty) item.deviceName!,
                if (item.customerPhone != null && item.customerPhone!.isNotEmpty) item.customerPhone!,
              ].join(' • '),
              style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              'Due Date: ${DateHelper.formatDate(item.paymentDueDate)}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: badgeColor),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _rescheduleItem(rootCtx, sheetCtx, item),
                    icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                    label: Text(
                      isOverdue ? 'New Date / Clear' : 'Change Date',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _collectForItem(rootCtx, sheetCtx, item),
                    icon: const Icon(Icons.payments_rounded, size: 15),
                    label: const Text(
                      'Collect Payment',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _navigateToItem(
    BuildContext rootCtx,
    BuildContext sheetCtx,
    PaymentReminderItem item,
  ) async {
    Navigator.pop(sheetCtx);
    if (item.type == 'sale') {
      final res = await SaleRepository().getSaleDetails(item.id);
      if (!rootCtx.mounted) return;
      if (res.success && res.data != null) {
        await Navigator.push(
          rootCtx,
          MaterialPageRoute(builder: (_) => SaleDetailsScreen(sale: res.data!)),
        );
        onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    } else {
      final res = await RepairRepository().getRepairDetails(item.id);
      if (!rootCtx.mounted) return;
      if (res.success && res.data != null) {
        await Navigator.push(
          rootCtx,
          MaterialPageRoute(builder: (_) => RepairDetailsScreen(repair: res.data!)),
        );
        onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    }
  }

  Future<void> _collectForItem(
    BuildContext rootCtx,
    BuildContext sheetCtx,
    PaymentReminderItem item,
  ) async {
    Navigator.pop(sheetCtx);
    if (item.type == 'sale') {
      final res = await SaleRepository().getSaleDetails(item.id);
      if (!rootCtx.mounted) return;
      if (res.success && res.data != null) {
        final result = await CollectPaymentDialog.show(rootCtx, sale: res.data!);
        if (result != null) onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    } else {
      final res = await RepairRepository().getRepairDetails(item.id);
      if (!rootCtx.mounted) return;
      if (res.success && res.data != null) {
        final result = await CollectRepairPaymentDialog.show(rootCtx, repair: res.data!);
        if (result != null) onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    }
  }

  Future<void> _rescheduleItem(
    BuildContext rootCtx,
    BuildContext sheetCtx,
    PaymentReminderItem item,
  ) async {
    final picked = await PaymentDueDatePickerField.showRescheduleBottomSheet(
      sheetCtx,
      initialDate: item.paymentDueDate,
      title: 'Update Payment Taking Date',
      subtitle: '${item.customerName} (${item.referenceNumber}) • Due ₹${item.amountDue.toStringAsFixed(0)}',
    );
    if (picked == null) return;

    final dueDateVal = picked.isEmpty ? null : picked;
    if (item.type == 'sale') {
      final res = await SaleRepository().updatePaymentDueDate(
        saleId: item.id,
        paymentDueDate: dueDateVal,
      );
      if (!rootCtx.mounted) return;
      if (res.success) {
        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
        AppFeedback.showSuccess(
          rootCtx,
          title: 'Updated',
          message: dueDateVal == null ? 'Payment reminder cleared.' : 'New payment date saved.',
        );
        onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    } else {
      final res = await RepairRepository().updatePaymentDueDate(
        repairId: item.id,
        paymentDueDate: dueDateVal,
      );
      if (!rootCtx.mounted) return;
      if (res.success) {
        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
        AppFeedback.showSuccess(
          rootCtx,
          title: 'Updated',
          message: dueDateVal == null ? 'Payment reminder cleared.' : 'New payment date saved.',
        );
        onUpdated();
      } else {
        AppFeedback.showError(rootCtx, error: res.message);
      }
    }
  }
}
