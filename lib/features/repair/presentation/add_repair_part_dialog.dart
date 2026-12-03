import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../inventory/data/inventory_repository.dart';
import '../../inventory/models/inventory_item.dart';
import '../data/repair_repository.dart';
import '../models/repair.dart';

class AddRepairPartDialog extends StatefulWidget {
  final Repair repair;
  final RepairPart? part;
  const AddRepairPartDialog({super.key, required this.repair, this.part});

  static Future<dynamic> show(BuildContext context, {required Repair repair, RepairPart? part}) {
    return showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: AddRepairPartDialog(repair: repair, part: part),
      ),
    );
  }

  @override
  State<AddRepairPartDialog> createState() => _AddRepairPartDialogState();
}

class _AddRepairPartDialogState extends State<AddRepairPartDialog> {
  final _repairRepository = RepairRepository();
  final _inventoryRepository = InventoryRepository();
  final _partNameController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _costPriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  final _notesController = TextEditingController();

  bool _isFromInventory = false;
  InventoryItem? _selectedInventoryItem;
  int? _linkedInventoryId;

  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _isEdit => widget.part != null;

  @override
  void initState() {
    super.initState();
    final p = widget.part;
    if (p != null) {
      _partNameController.text = p.partName;
      _qtyController.text = p.quantity.toString();
      _linkedInventoryId = p.inventoryItemId;
      _isFromInventory = p.inventoryItemId != null;
      if (p.costPrice != null && p.costPrice! > 0) {
        _costPriceController.text = p.costPrice!.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');
      }
      if (p.sellingPrice > 0) {
        _sellingPriceController.text = p.sellingPrice.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');
      }
      if (p.notes != null && p.notes!.isNotEmpty) {
        _notesController.text = p.notes!;
      }
    }
  }

  @override
  void dispose() {
    _partNameController.dispose();
    _qtyController.dispose();
    _costPriceController.dispose();
    _sellingPriceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _formatPrice(double val) {
    return val.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');
  }

  Future<void> _openInventoryPickerSheet() async {
    final searchCtrl = TextEditingController();
    Timer? debounce;
    List<InventoryItem> items = [];
    bool isLoading = true;
    bool initialized = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> loadItems(String query) async {
              setSheetState(() => isLoading = true);
              final res = await _inventoryRepository.getInventory(
                search: query.trim().isEmpty ? null : query.trim(),
                stockStatus: 'in_stock',
                sort: 'newest',
                page: 1,
                perPage: 50,
              );
              if (ctx.mounted) {
                setSheetState(() {
                  items = (res.success && res.data != null) ? res.data!.items : [];
                  isLoading = false;
                });
              }
            }

            if (!initialized) {
              initialized = true;
              loadItems('');
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.of(ctx).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Choose Part from Inventory',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            debounce?.cancel();
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: searchCtrl,
                      onChanged: (val) {
                        debounce?.cancel();
                        debounce = Timer(const Duration(milliseconds: 350), () {
                          loadItems(val);
                        });
                      },
                      decoration: InputDecoration(
                        hintText: 'Search part name, SKU, brand, model...',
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
                    Flexible(
                      child: isLoading
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : items.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32),
                                  child: Center(
                                    child: Text(
                                      'No in-stock inventory items found.',
                                      style: TextStyle(color: AppColors.textMuted),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: items.length,
                                  separatorBuilder: (_, __) => const Divider(height: 1),
                                  itemBuilder: (c, idx) {
                                    final item = items[idx];
                                    final isSelected = _linkedInventoryId == item.id;
                                    final meta = [
                                      if (item.brand != null && item.brand!.isNotEmpty) item.brand!,
                                      if (item.model != null && item.model!.isNotEmpty) item.model!,
                                      if (item.category.isNotEmpty) item.category,
                                    ].join(' • ');

                                    return ListTile(
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      title: Text(
                                        item.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                          color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (meta.isNotEmpty)
                                            Text(meta, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Buy: ₹${_formatPrice(item.purchasePrice)}  |  Sell: ₹${_formatPrice(item.sellingPrice)}',
                                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                                          ),
                                        ],
                                      ),
                                      trailing: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: item.isLowStock ? Colors.amber.shade50 : Colors.green.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: item.isLowStock ? Colors.amber.shade300 : Colors.green.shade300,
                                          ),
                                        ),
                                        child: Text(
                                          '${item.currentStock} ${item.unit}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: item.isLowStock ? Colors.amber.shade900 : Colors.green.shade800,
                                          ),
                                        ),
                                      ),
                                      onTap: () {
                                        debounce?.cancel();
                                        Navigator.pop(ctx);
                                        setState(() {
                                          _isFromInventory = true;
                                          _selectedInventoryItem = item;
                                          _linkedInventoryId = item.id;
                                          _partNameController.text = item.name;
                                          _costPriceController.text = _formatPrice(item.purchasePrice);
                                          _sellingPriceController.text = _formatPrice(item.sellingPrice);
                                          _errorMessage = null;
                                        });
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
        );
      },
    );
  }

  Future<void> _submitPart() async {
    final name = _partNameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Please enter part name.');
      return;
    }

    final qty = int.tryParse(_qtyController.text.trim()) ?? 0;
    if (qty <= 0) {
      setState(() => _errorMessage = 'Quantity must be at least 1.');
      return;
    }

    if (!_isEdit && _selectedInventoryItem != null && qty > _selectedInventoryItem!.currentStock) {
      setState(() => _errorMessage =
          'Only ${_selectedInventoryItem!.currentStock} ${_selectedInventoryItem!.unit} available in inventory.');
      return;
    }

    final costPriceText = _costPriceController.text.trim();
    final double? costPrice = costPriceText.isNotEmpty ? double.tryParse(costPriceText) : null;
    final sellingPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final res = _isEdit
          ? await _repairRepository.updatePart(
              partId: widget.part!.id,
              inventoryItemId: _linkedInventoryId,
              partName: name,
              quantity: qty,
              costPrice: costPrice,
              sellingPrice: sellingPrice,
              notes: _notesController.text.trim(),
            )
          : await _repairRepository.addPart(
              repairId: widget.repair.id,
              inventoryItemId: _linkedInventoryId,
              partName: name,
              quantity: qty,
              costPrice: costPrice,
              sellingPrice: sellingPrice,
              notes: _notesController.text.trim(),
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
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.build_circle_rounded, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_isEdit ? 'Edit Part Used' : 'Add Part Used', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20, color: Colors.grey),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Mode Selector: Manual vs From Inventory
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _isFromInventory = false;
                          _selectedInventoryItem = null;
                          _linkedInventoryId = null;
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !_isFromInventory ? AppColors.primary : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Manual Entry',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: !_isFromInventory ? Colors.white : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() => _isFromInventory = true);
                        if (_selectedInventoryItem == null) {
                          _openInventoryPickerSheet();
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _isFromInventory ? AppColors.primary : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'From Inventory',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: _isFromInventory ? Colors.white : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_isFromInventory) ...[
                InkWell(
                  onTap: _openInventoryPickerSheet,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 18, color: Colors.blue.shade800),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _selectedInventoryItem != null
                                ? '${_selectedInventoryItem!.name} (Stock: ${_selectedInventoryItem!.currentStock} ${_selectedInventoryItem!.unit})'
                                : (_linkedInventoryId != null
                                    ? 'Linked to Inventory #$_linkedInventoryId (Tap to change)'
                                    : 'Tap to choose part from Inventory...'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade900,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.search_rounded, size: 18, color: AppColors.primary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(6)),
                  child: Text(_errorMessage!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
                ),
                const SizedBox(height: 12),
              ],
              CustomTextField(
                label: 'Part Name *',
                hint: 'e.g. Original Display / Battery / Charging Port',
                controller: _partNameController,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 72,
                    child: CustomTextField(
                      label: 'Qty *',
                      hint: '1',
                      controller: _qtyController,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CustomTextField(
                      label: 'Purchase Price (₹)',
                      hint: '0.00',
                      controller: _costPriceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CustomTextField(
                      label: 'Selling Price (₹)',
                      hint: '0.00',
                      controller: _sellingPriceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CustomTextField(
                label: 'Notes (Optional)',
                hint: 'Supplier or part warranty note',
                controller: _notesController,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitPart,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(_isEdit ? 'Update Part' : 'Add Part to Repair', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
