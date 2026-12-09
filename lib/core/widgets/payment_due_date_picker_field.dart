import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utils/date_helper.dart';

class PaymentDueDatePickerField extends StatelessWidget {
  final String? selectedDate;
  final ValueChanged<String?> onChanged;
  final String label;
  final String helperText;

  const PaymentDueDatePickerField({
    super.key,
    required this.selectedDate,
    required this.onChanged,
    this.label = 'Remaining Payment Due Date (Optional)',
    this.helperText = 'Get notified on Dashboard 1 day before & on due date',
  });

  static String _toIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Future<String?> showRescheduleBottomSheet(
    BuildContext context, {
    String? initialDate,
    required String title,
    String? subtitle,
  }) async {
    String? tempDate = initialDate;
    return showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.event_repeat_rounded, color: AppColors.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            if (subtitle != null && subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PaymentDueDatePickerField(
                    selectedDate: tempDate,
                    onChanged: (val) => setSheetState(() => tempDate = val),
                    label: 'Select New Payment Taking Date',
                    helperText: 'You will be reminded 1 day before and on this date.',
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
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
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, tempDate ?? ''),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            tempDate != null && tempDate!.isNotEmpty ? 'Update Due Date' : 'Clear Due Date',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final presets = [0, 1, 3, 7, 10, 15];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : Colors.amber.shade50.withOpacity(0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selectedDate != null && selectedDate!.isNotEmpty
              ? AppColors.primary.withOpacity(0.4)
              : Colors.amber.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                size: 16,
                color: selectedDate != null && selectedDate!.isNotEmpty ? AppColors.primary : Colors.amber.shade800,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                  ),
                ),
              ),
              if (selectedDate != null && selectedDate!.isNotEmpty)
                InkWell(
                  onTap: () => onChanged(null),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.red.shade600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            helperText,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...presets.map((days) {
                final targetIso = _toIsoDate(today.add(Duration(days: days)));
                final isSelected = selectedDate == targetIso;
                final chipLabel = days == 0 ? 'Today' : (days == 1 ? 'Tomorrow' : '+$days Days');
                return ChoiceChip(
                  label: Text(chipLabel, style: TextStyle(fontSize: 11.5, color: isSelected ? Colors.white : null)),
                  selected: isSelected,
                  selectedColor: AppColors.primary,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onChanged(isSelected ? null : targetIso),
                );
              }),
              ActionChip(
                avatar: Icon(
                  Icons.calendar_month_rounded,
                  size: 14,
                  color: selectedDate != null && selectedDate!.isNotEmpty ? AppColors.primary : AppColors.textSecondary,
                ),
                label: Text(
                  selectedDate != null && selectedDate!.isNotEmpty
                      ? DateHelper.formatDate(selectedDate!)
                      : 'Pick Date',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selectedDate != null && selectedDate!.isNotEmpty ? FontWeight.bold : FontWeight.w500,
                    color: selectedDate != null && selectedDate!.isNotEmpty ? AppColors.primary : null,
                  ),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final initial = (selectedDate != null && selectedDate!.isNotEmpty)
                      ? (DateTime.tryParse(selectedDate!) ?? today.add(const Duration(days: 7)))
                      : today.add(const Duration(days: 7));
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial.isBefore(today) ? today : initial,
                    firstDate: today,
                    lastDate: today.add(const Duration(days: 365 * 2)),
                  );
                  if (picked != null) {
                    onChanged(_toIsoDate(picked));
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
