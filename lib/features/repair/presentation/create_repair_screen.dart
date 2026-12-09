import 'dart:convert';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/pattern_lock_widget.dart';
import '../../warranty/data/warranty_repository.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_feedback.dart';
import '../../../core/utils/whatsapp_helper.dart';
import '../../../core/storage/preferences_storage.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_searchable_bottom_sheet.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/payment_due_date_picker_field.dart';
import '../../../core/widgets/whatsapp_icon.dart';
import '../../customer/data/customer_repository.dart';
import '../../customer/models/customer.dart';
import '../../customer/presentation/widgets/quick_add_customer_modal.dart';
import '../../device/data/device_repository.dart';
import '../../device/models/device.dart';
import '../../device/presentation/widgets/quick_add_device_modal.dart';
import '../../technician/data/technician_repository.dart';
import '../../technician/models/technician.dart';
import '../../technician/presentation/widgets/quick_add_technician_modal.dart';
import '../data/repair_repository.dart';
import '../models/repair.dart';

class CreateRepairScreen extends StatefulWidget {
  final Customer? initialCustomer;
  final Device? initialDevice;
  const CreateRepairScreen({super.key, this.initialCustomer, this.initialDevice});

  @override
  State<CreateRepairScreen> createState() => _CreateRepairScreenState();
}

class _CreateRepairScreenState extends State<CreateRepairScreen> {
  final _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
    final _repairRepository = RepairRepository();
  final _warrantyRepository = WarrantyRepository();
  bool _addWarrantyOnCreate = false;
  int _selectedWarrantyDays = 180;
  final _warrantyTermsController = TextEditingController();
  static const List<Map<String, String>> _warrantyPresets = [
    {
      'label': 'Service Center Warranty',
      'text': 'Official Brand Service Center Warranty. Customer can claim directly at authorized service center with invoice.',
    },
    {
      'label': 'Shop Testing Warranty',
      'text': 'Shop Testing Warranty. Covers hardware & manufacturing defects. Physical and liquid damage void.',
    },
    {
      'label': 'Display & Touch Only',
      'text': 'Covers screen and touch failure only. Glass crack, black spot, lines, drop or liquid damage strictly void.',
    },
    {
      'label': 'Parts Replaced Only',
      'text': 'Covers repair & replaced parts only. Physical damage, water ingress, or unauthorized opening voids warranty.',
    },
    {
      'label': 'Full Device Warranty',
      'text': 'Comprehensive device warranty covering internal components. Excludes physical drop and liquid exposure.',
    },
  ];
  final _customerRepository = CustomerRepository();
  final _deviceRepository = DeviceRepository();
  final _technicianRepository = TechnicianRepository();
  Technician? _selectedTechnician;
  List<Technician> _technicianList = [];
  bool _isLoadingTechnicians = false;

  Customer? _selectedCustomer;
  Device? _selectedDevice;
  List<Customer> _customerList = [];
  List<Device> _deviceList = [];
  bool _isLoadingCustomers = false;
  bool _isLoadingDevices = false;

  final _problemController = TextEditingController();
  final _conditionNotesController = TextEditingController();
  final _accessoriesNotesController = TextEditingController();
  final _pinPasscodeController = TextEditingController();
  final _estimatedCostController = TextEditingController();
  final _technicianEarningController = TextEditingController();
  final _advancePaymentController = TextEditingController();
  final _customerNotesController = TextEditingController();
  final _internalNotesController = TextEditingController();
  final _paymentNotesController = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  File? _frontPhotoFile;
  File? _backPhotoFile;
  File? _customerPhotoFile;

  DateTime _dateReceived = DateTime.now();
  DateTime? _expectedDeliveryDate;
  TimeOfDay? _expectedDeliveryTime;
  String? _paymentDueDate;
  String _paymentMethod = 'cash';
  bool _obscurePin = true;
  bool _isPatternMode = false;
  List<int> _patternPoints = [];

  Future<void> _openPatternDialog() async {
    final result = await PatternLockDialog.show(context, initialPattern: _patternPoints);
    if (result != null && result.length >= 2) {
      setState(() {
        _isPatternMode = true;
        _patternPoints = result;
        _pinPasscodeController.text = PatternHelper.formatPattern(_patternPoints);
      });
    }
  }

  // Conditions Selection
  final List<String> _availableConditions = [
    'Screen damaged',
    'Body damaged',
    'Back glass damaged',
    'Camera damaged',
    'Water damage',
    'Power button issue',
    'Charging port issue',
    'Battery issue',
    'Speaker issue',
    'No network',
  ];
  final Set<String> _selectedConditions = {};

  // Accessories Selection
  final List<String> _availableAccessories = [
    'Charger',
    'Cable',
    'SIM',
    'Memory Card',
    'Cover',
    'Box',
    'Other',
  ];
  final Set<String> _selectedAccessories = {};

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomer != null) {
      _selectedCustomer = widget.initialCustomer;
      _loadDevicesForCustomer(widget.initialCustomer!.id);
    }
    if (widget.initialDevice != null) {
      _selectedDevice = widget.initialDevice;
      if (_selectedCustomer == null && widget.initialDevice!.customer != null) {
        _selectedCustomer = widget.initialDevice!.customer;
        _loadDevicesForCustomer(widget.initialDevice!.customer!.id);
      }
    }
    _loadCustomers();
    _loadTechnicians();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _problemController.dispose();
    _conditionNotesController.dispose();
    _accessoriesNotesController.dispose();
    _pinPasscodeController.dispose();
    _estimatedCostController.dispose();
    _technicianEarningController.dispose();
    _advancePaymentController.dispose();
    _paymentNotesController.dispose();
    _customerNotesController.dispose();
    _internalNotesController.dispose();
    super.dispose();
  }

  void _showFormError(String errorMsg) {
    FocusManager.instance.primaryFocus?.unfocus();
    AppFeedback.showError(context, error: errorMsg);
    setState(() => _errorMessage = errorMsg);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  StateSetter? _activeCustomerModalState;
  StateSetter? _activeDeviceModalState;
  StateSetter? _activeTechnicianModalState;

  Future<void> _loadTechnicians() async {
    if (!mounted) return;
    setState(() => _isLoadingTechnicians = true);
    _activeTechnicianModalState?.call(() {});
    try {
      final res = await _technicianRepository.getTechnicians(status: 'active');
      if (mounted) {
        if (res.success && res.data != null) {
          setState(() {
            _technicianList = res.data!.technicians;
            _isLoadingTechnicians = false;
          });
        } else {
          setState(() => _isLoadingTechnicians = false);
        }
        _activeTechnicianModalState?.call(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingTechnicians = false);
        _activeTechnicianModalState?.call(() {});
      }
    }
  }

  Future<void> _loadCustomers() async {
    if (!mounted) return;
    setState(() => _isLoadingCustomers = true);
    _activeCustomerModalState?.call(() {});
    try {
      final res = await _customerRepository.getCustomers();
      if (mounted) {
        if (res.success && res.data != null) {
          setState(() {
            _customerList = res.data!;
            _isLoadingCustomers = false;
          });
        } else {
          setState(() => _isLoadingCustomers = false);
        }
        _activeCustomerModalState?.call(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingCustomers = false);
        _activeCustomerModalState?.call(() {});
      }
    }
  }

  Future<void> _loadDevicesForCustomer(int customerId) async {
    if (!mounted) return;
    setState(() => _isLoadingDevices = true);
    _activeDeviceModalState?.call(() {});
    try {
      final res = await _deviceRepository.getDevicesForCustomer(customerId);
      if (mounted) {
        if (res.success && res.data != null) {
          setState(() {
            _deviceList = res.data!;
            _isLoadingDevices = false;
          });
        } else {
          setState(() => _isLoadingDevices = false);
        }
        _activeDeviceModalState?.call(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingDevices = false);
        _activeDeviceModalState?.call(() {});
      }
    }
  }

  void _showCustomerSearchBottomSheet() {
    String filterQuery = '';

    if (_customerList.isEmpty && !_isLoadingCustomers) {
      _loadCustomers();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            _activeCustomerModalState = setModalState;
            final filteredCustomers = _customerList.where((c) {
              final q = filterQuery.toLowerCase();
              return c.name.toLowerCase().contains(q) || c.mobile.contains(q);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Select Customer',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              final newCust = await QuickAddCustomerModal.show(context);
                              if (newCust != null && mounted) {
                                setState(() {
                                  _customerList.insert(0, newCust);
                                  _selectedCustomer = newCust;
                                  _selectedDevice = null;
                                  _deviceList = [];
                                });
                                _loadDevicesForCustomer(newCust.id);
                                Navigator.pop(ctx);
                              }
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('+ Add Customer', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  TextField(
                    onChanged: (val) {
                      setModalState(() => filterQuery = val);
                    },
                    decoration: InputDecoration(
                      hintText: 'Search by customer name or mobile...',
                      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _isLoadingCustomers
                        ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                        : filteredCustomers.isEmpty
                            ? AppEmptyState(
                                icon: Icons.person_off_outlined,
                                title: 'No Customers Found',
                                description: 'Add your first customer to continue creating repair job.',
                                actionLabel: '+ Add Customer',
                                onActionPressed: () async {
                                  final newCust = await QuickAddCustomerModal.show(context);
                                  if (newCust != null && mounted) {
                                    setState(() {
                                      _customerList.insert(0, newCust);
                                      _selectedCustomer = newCust;
                                      _selectedDevice = null;
                                      _deviceList = [];
                                    });
                                    _loadDevicesForCustomer(newCust.id);
                                    Navigator.pop(ctx);
                                  }
                                },
                              )
                            : ListView.separated(
                                itemCount: filteredCustomers.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (context, idx) {
                                  final customer = filteredCustomers[idx];
                                  final isSelected = _selectedCustomer?.id == customer.id;
                                  return ListTile(
                                    title: Text(
                                      customer.name,
                                      style: TextStyle(
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                        color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                      ),
                                    ),
                                    subtitle: Text(customer.mobile, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                    trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                                    onTap: () {
                                      setState(() {
                                        _selectedCustomer = customer;
                                        _selectedDevice = null;
                                        _deviceList = [];
                                      });
                                      _loadDevicesForCustomer(customer.id);
                                      Navigator.pop(ctx);
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) => _activeCustomerModalState = null);
  }

  void _showDeviceSearchBottomSheet() {
    if (_selectedCustomer == null) return;
    String filterQuery = '';

    if (_deviceList.isEmpty && !_isLoadingDevices) {
      _loadDevicesForCustomer(_selectedCustomer!.id);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            _activeDeviceModalState = setModalState;
            final filteredDevices = _deviceList.where((d) {
              final q = filterQuery.toLowerCase();
              return d.brand.toLowerCase().contains(q) ||
                  d.model.toLowerCase().contains(q) ||
                  (d.imei1 != null && d.imei1!.contains(q));
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Select Customer Device',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              final newDev = await QuickAddDeviceModal.show(
                                context,
                                customerId: _selectedCustomer!.id,
                                customerName: _selectedCustomer!.name,
                              );
                              if (newDev != null && mounted) {
                                setState(() {
                                  _deviceList.insert(0, newDev);
                                  _selectedDevice = newDev;
                                });
                                Navigator.pop(ctx);
                              }
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('+ Add Device', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  TextField(
                    onChanged: (val) {
                      setModalState(() => filterQuery = val);
                    },
                    decoration: InputDecoration(
                      hintText: 'Search model, brand, IMEI...',
                      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _isLoadingDevices
                        ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                        : filteredDevices.isEmpty
                            ? AppEmptyState(
                                icon: Icons.devices_other_outlined,
                                title: 'No Devices Found',
                                description: 'Add a device for ${_selectedCustomer?.name} to proceed.',
                                actionLabel: '+ Add Device',
                                onActionPressed: () async {
                                  final newDev = await QuickAddDeviceModal.show(
                                    context,
                                    customerId: _selectedCustomer!.id,
                                    customerName: _selectedCustomer!.name,
                                  );
                                  if (newDev != null && mounted) {
                                    setState(() {
                                      _deviceList.insert(0, newDev);
                                      _selectedDevice = newDev;
                                    });
                                    Navigator.pop(ctx);
                                  }
                                },
                              )
                            : ListView.separated(
                                itemCount: filteredDevices.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (context, idx) {
                                  final device = filteredDevices[idx];
                                  final isSelected = _selectedDevice?.id == device.id;
                                  final imeiStr = device.imei1 != null ? 'IMEI: ${device.imei1}' : '';
                                  return ListTile(
                                    title: Text(
                                      '${device.brand} ${device.model}',
                                      style: TextStyle(
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                        color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                      ),
                                    ),
                                    subtitle: imeiStr.isNotEmpty ? Text(imeiStr, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)) : null,
                                    trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                                    onTap: () {
                                      setState(() {
                                        _selectedDevice = device;
                                      });
                                      Navigator.pop(ctx);
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) => _activeDeviceModalState = null);
  }

  void _showTechnicianSearchBottomSheet() {
    String filterQuery = '';

    if (_technicianList.isEmpty && !_isLoadingTechnicians) {
      _loadTechnicians();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            _activeTechnicianModalState = setModalState;
            final filteredTechs = _technicianList.where((t) {
              final q = filterQuery.toLowerCase();
              return t.name.toLowerCase().contains(q) ||
                  (t.mobile != null && t.mobile!.contains(q)) ||
                  (t.specialization != null && t.specialization!.toLowerCase().contains(q));
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Select Technician',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              final newTech = await QuickAddTechnicianModal.show(context);
                              if (newTech != null && mounted) {
                                setState(() {
                                  _technicianList.insert(0, newTech);
                                  _selectedTechnician = newTech;
                                });
                                Navigator.pop(ctx);
                              }
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('+ Add Tech', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  TextField(
                    onChanged: (val) {
                      setModalState(() => filterQuery = val);
                    },
                    decoration: InputDecoration(
                      hintText: 'Search technician name or skill...',
                      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _isLoadingTechnicians
                        ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                        : filteredTechs.isEmpty
                            ? AppEmptyState(
                                icon: Icons.engineering_outlined,
                                title: 'No Technicians Found',
                                description: 'Add your first technician to assign repair jobs.',
                                actionLabel: '+ Add Technician',
                                onActionPressed: () async {
                                  final newTech = await QuickAddTechnicianModal.show(context);
                                  if (newTech != null && mounted) {
                                    setState(() {
                                      _technicianList.insert(0, newTech);
                                      _selectedTechnician = newTech;
                                    });
                                    Navigator.pop(ctx);
                                  }
                                },
                              )
                            : ListView.separated(
                                itemCount: filteredTechs.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (context, idx) {
                                  final tech = filteredTechs[idx];
                                  final isSelected = _selectedTechnician?.id == tech.id;
                                  final spec = tech.specialization ?? 'General Technician';
                                  return ListTile(
                                    title: Text(
                                      tech.name,
                                      style: TextStyle(
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                        color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                      ),
                                    ),
                                    subtitle: Text(spec, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                    trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
                                    onTap: () {
                                      setState(() {
                                        _selectedTechnician = tech;
                                      });
                                      Navigator.pop(ctx);
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) => _activeTechnicianModalState = null);
  }

  Future<void> _showPhotoPickerSheet(String slot) async {
    String title = 'Device Photo';
    String desc = 'Take a clear photo';
    if (slot == 'front') {
      title = 'Mobile Front Photo';
      desc = 'Take a clear photo of the screen and front condition';
    } else if (slot == 'back') {
      title = 'Mobile Back Photo';
      desc = 'Take a clear photo of the rear panel, camera or body condition';
    } else if (slot == 'customer') {
      title = 'Customer Live Photo';
      desc = 'Capture customer photo live when receiving or delivering device';
    }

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
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
                const SizedBox(height: 14),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt_rounded, color: AppColors.primary),
                  ),
                  title: Text(
                    slot == 'customer' ? 'Capture Live Customer Photo (Camera)' : 'Take Photo with Camera',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    slot == 'customer' ? 'Capture live photo of the customer right now' : 'Capture condition right now',
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _pickImage(slot, ImageSource.camera);
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_library_rounded, color: AppColors.accent),
                  ),
                  title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Select existing photo from device storage'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _pickImage(slot, ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickImage(String slot, ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() {
          if (slot == 'front') {
            _frontPhotoFile = File(picked.path);
          } else if (slot == 'back') {
            _backPhotoFile = File(picked.path);
          } else if (slot == 'customer') {
            _customerPhotoFile = File(picked.path);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, message: 'Failed to pick image: $e');
      }
    }
  }

  Widget _buildPhotoSlot({
    required String title,
    required String subtitle,
    required IconData icon,
    required File? file,
    required VoidCallback onPick,
    required VoidCallback onRemove,
    Color activeColor = AppColors.primary,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: file != null ? activeColor.withOpacity(0.5) : Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: activeColor.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: activeColor, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  ],
                ),
              ),
              if (file != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 12, color: Colors.green),
                      SizedBox(width: 4),
                      Text('Selected', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (file != null) ...[
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    file,
                    height: 140,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: InkWell(
                    onTap: onRemove,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: InkWell(
                    onTap: onPick,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text('Change', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            InkWell(
              onTap: onPick,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: activeColor.withOpacity(0.35), width: 1.2),
                  borderRadius: BorderRadius.circular(10),
                  color: activeColor.withOpacity(0.04),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo_outlined, size: 18, color: activeColor),
                    const SizedBox(width: 8),
                    Text('Tap to Capture or Upload', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: activeColor)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _submitRepair() async {
    if (!_formKey.currentState!.validate()) {
      _showFormError('Please fill out all required fields marked with *');
      return;
    }

    if (_selectedCustomer == null) {
      _showFormError('Please select or add a customer for this repair.');
      return;
    }

    if (_selectedDevice == null) {
      _showFormError('Please select or add a device for this repair.');
      return;
    }

    if (_problemController.text.trim().isEmpty) {
      _showFormError('Please describe the repair issue/problem.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final estimatedCost = double.tryParse(_estimatedCostController.text.trim()) ?? 0.0;
      final technicianEarning = double.tryParse(_technicianEarningController.text.trim()) ?? 0.0;
      final advancePayment = double.tryParse(_advancePaymentController.text.trim()) ?? 0.0;

      final dateReceivedStr = _dateReceived.toIso8601String().split('T')[0];
      String? dateStr;
      if (_expectedDeliveryDate != null) {
        dateStr = _expectedDeliveryDate!.toIso8601String().split('T')[0];
      }
      String? timeStr;
      if (_expectedDeliveryDate != null && _expectedDeliveryTime != null) {
        timeStr = '${_expectedDeliveryTime!.hour.toString().padLeft(2, '0')}:${_expectedDeliveryTime!.minute.toString().padLeft(2, '0')}';
      }

      String? frontPayload;
      if (_frontPhotoFile != null) {
        final bytes = await _frontPhotoFile!.readAsBytes();
        frontPayload = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      }
      String? backPayload;
      if (_backPhotoFile != null) {
        final bytes = await _backPhotoFile!.readAsBytes();
        backPayload = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      }
      String? customerPayload;
      if (_customerPhotoFile != null) {
        final bytes = await _customerPhotoFile!.readAsBytes();
        customerPayload = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      }

      final response = await _repairRepository.createRepair(
        customerId: _selectedCustomer!.id,
        deviceId: _selectedDevice!.id,
        technicianId: _selectedTechnician?.id,
        problemDescription: _problemController.text.trim(),
        technicianEarning: technicianEarning,
        deviceCondition: _selectedConditions.toList(),
        conditionNotes: _conditionNotesController.text.trim(),
        accessoriesReceived: _selectedAccessories.toList(),
        accessoriesNotes: _accessoriesNotesController.text.trim(),
        pinPasscode: _pinPasscodeController.text.trim(),
        devicePhoto: frontPayload,
        devicePhotoBack: backPayload,
        customerPhoto: customerPayload,
        dateReceived: dateReceivedStr,
        expectedDeliveryDate: dateStr,
        expectedDeliveryTime: timeStr,
        estimatedCost: estimatedCost,
        paymentAmount: advancePayment,
        paymentMethod: _paymentMethod,
        paymentNotes: _paymentNotesController.text.trim(),
        paymentDueDate: (estimatedCost - advancePayment) > 0.01 ? _paymentDueDate : null,
        customerNotes: _customerNotesController.text.trim(),
        internalNotes: _internalNotesController.text.trim(),
      );

      if (mounted) {
        if (response.success && response.data != null) {
                    var createdRepair = response.data!;
          if (_addWarrantyOnCreate && _selectedCustomer != null && _selectedDevice != null) {
            try {
              final startDateStr = _dateReceived.toIso8601String().split('T')[0];
              await _warrantyRepository.createWarranty(
                customerId: _selectedCustomer!.id,
                deviceId: _selectedDevice!.id,
                warrantyType: 'repair',
                durationDays: _selectedWarrantyDays,
                repairId: createdRepair.id,
                warrantyStartDate: startDateStr,
                warrantyTerms: _warrantyTermsController.text.trim(),
              );
            } catch (_) {}
          }
          if (createdRepair.customer == null && _selectedCustomer != null) {
            createdRepair = Repair(
              id: createdRepair.id,
              shopId: createdRepair.shopId,
              customerId: createdRepair.customerId,
              deviceId: createdRepair.deviceId,
              technicianId: createdRepair.technicianId,
              technicianName: createdRepair.technicianName,
              jobNumber: createdRepair.jobNumber,
              dateReceived: createdRepair.dateReceived,
              expectedDeliveryDate: createdRepair.expectedDeliveryDate,
              expectedDeliveryTime: createdRepair.expectedDeliveryTime,
              deliveredDate: createdRepair.deliveredDate,
              problemDescription: createdRepair.problemDescription,
              deviceCondition: createdRepair.deviceCondition,
              conditionNotes: createdRepair.conditionNotes,
              accessoriesReceived: createdRepair.accessoriesReceived,
              accessoriesNotes: createdRepair.accessoriesNotes,
              pinPasscode: createdRepair.pinPasscode,
              devicePhoto: createdRepair.devicePhoto,
              estimatedCost: createdRepair.estimatedCost,
              finalCost: createdRepair.finalCost,
              labourCost: createdRepair.labourCost,
              amountPaid: createdRepair.amountPaid,
              amountDue: createdRepair.amountDue,
              repairStatus: createdRepair.repairStatus,
              customerNotes: createdRepair.customerNotes,
              internalNotes: createdRepair.internalNotes,
              createdBy: createdRepair.createdBy,
              creatorName: createdRepair.creatorName,
              customer: _selectedCustomer,
              device: _selectedDevice,
              parts: createdRepair.parts,
              payments: createdRepair.payments,
              createdAt: createdRepair.createdAt,
              updatedAt: createdRepair.updatedAt,
            );
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Job Card  created successfully!'),
              backgroundColor: Colors.green.shade700,
            ),
          );

          final jobDisplayNum = createdRepair.jobNumber.isNotEmpty ? '#${createdRepair.jobNumber}' : '';
          final initialLangCode = await PreferencesStorage().getWhatsAppLanguage();
          var selectedLang = WhatsAppLanguage.fromCode(initialLangCode);

          if (mounted) {
            await showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => StatefulBuilder(
                builder: (context, setDialogState) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: const Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: Colors.green, size: 24),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Job Card Created'),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Job Card $jobDisplayNum has been created successfully.'),
                      const SizedBox(height: 12),
                      const Text('Would you like to send a WhatsApp notification to the customer now?'),
                      const SizedBox(height: 14),
                      WhatsAppLanguageSelector(
                        compact: true,
                        selectedLanguage: selectedLang,
                        onLanguageChanged: (lang) {
                          setDialogState(() {
                            selectedLang = lang;
                          });
                          PreferencesStorage().saveWhatsAppLanguage(lang.code);
                        },
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Skip / Done'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await WhatsAppHelper.sendRepairWhatsAppMessage(
                          context,
                          createdRepair,
                          language: selectedLang,
                        );
                      },
                      icon: const WhatsAppIcon(size: 18, showBackground: false),
                      label: const Text('Send WhatsApp'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

            if (mounted) {
              Navigator.pop(context, true);
            }
        } else {
          _showFormError(response.message);
        }
      }
    } catch (e) {
      if (mounted) {
        _showFormError(e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Create Repair Job Card'),
        backgroundColor: AppColors.primary,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.error.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppColors.error, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // 1. Customer & Device Selection Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.person_pin_rounded, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Customer & Device *', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: _showCustomerSearchBottomSheet,
                      borderRadius: BorderRadius.circular(10),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Customer *',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          prefixIcon: const Icon(Icons.person_rounded, color: AppColors.primary),
                          suffixIcon: const Icon(Icons.search_rounded, size: 22, color: AppColors.primary),
                        ),
                        child: Text(
                          _selectedCustomer != null
                              ? '${_selectedCustomer!.name} (${_selectedCustomer!.mobile})'
                              : (_isLoadingCustomers ? 'Loading customers...' : 'Tap to search & select customer (${_customerList.length} registered)'),
                          style: TextStyle(
                            color: _selectedCustomer == null ? AppColors.textMuted : AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: _selectedCustomer != null ? FontWeight.w600 : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_selectedCustomer != null) ...[
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: _showDeviceSearchBottomSheet,
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Customer Device *',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            prefixIcon: const Icon(Icons.phone_android_rounded, color: AppColors.primary),
                            suffixIcon: const Icon(Icons.search_rounded, size: 22, color: AppColors.primary),
                          ),
                          child: Text(
                            _selectedDevice != null
                                ? '${_selectedDevice!.brand} ${_selectedDevice!.model}${_selectedDevice!.imei1 != null ? ' (IMEI: ${_selectedDevice!.imei1})' : ''}'
                                : (_isLoadingDevices ? 'Loading devices...' : 'Tap to search & select device (${_deviceList.length} available)'),
                            style: TextStyle(
                              color: _selectedDevice == null ? AppColors.textMuted : AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: _selectedDevice != null ? FontWeight.w600 : FontWeight.normal,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

                            // Technician Selection Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.engineering_rounded, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Assign Technician', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text('Assign an active technician to handle this repair job', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: _showTechnicianSearchBottomSheet,
                      borderRadius: BorderRadius.circular(10),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Assign Technician (Optional)',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          prefixIcon: const Icon(Icons.engineering_rounded, color: AppColors.primary),
                          suffixIcon: const Icon(Icons.search_rounded, size: 22, color: AppColors.primary),
                        ),
                        child: Text(
                          _selectedTechnician != null
                              ? '${_selectedTechnician!.name}${_selectedTechnician!.specialization != null ? ' (${_selectedTechnician!.specialization})' : ''}'
                              : (_isLoadingTechnicians ? 'Loading technicians...' : 'Tap to search & select technician (${_technicianList.length} available)'),
                          style: TextStyle(
                            color: _selectedTechnician == null ? AppColors.textMuted : AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: _selectedTechnician != null ? FontWeight.w600 : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_selectedTechnician != null) ...[
                      const SizedBox(height: 12),
                      CustomTextField(
                        label: 'Technician Earning (\u{20B9})',
                        hint: 'Enter fixed earning for technician (e.g. 200)',
                        controller: _technicianEarningController,
                        keyboardType: TextInputType.number,
                        prefixIcon: Icons.currency_rupee_rounded,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Builder(
                        builder: (ctx) {
                          final repairCost = double.tryParse(_estimatedCostController.text) ?? 0.0;
                          final techEarning = double.tryParse(_technicianEarningController.text) ?? 0.0;
                          final shopShare = (repairCost - techEarning) < 0 ? 0.0 : (repairCost - techEarning);
                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Shop Share: \u{20B9}${shopShare.toStringAsFixed(2)}',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade900, fontSize: 12),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Tech Earning: \u{20B9}${techEarning.toStringAsFixed(2)}',
                                    textAlign: TextAlign.end,
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade900, fontSize: 12),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 2. Complaint & Problem Description Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.report_problem_outlined, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Problem & Complaint *', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      label: 'Customer Problem Description *',
                      hint: 'e.g. Display glass broken, touch not working after fall',
                      controller: _problemController,
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. Device Condition Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.checklist_rounded, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Device Condition at Receiving', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _availableConditions.map((cond) {
                        final isSelected = _selectedConditions.contains(cond);
                        return FilterChip(
                          label: Text(cond),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedConditions.add(cond);
                              } else {
                                _selectedConditions.remove(cond);
                              }
                            });
                          },
                          selectedColor: AppColors.primary.withOpacity(0.2),
                          checkmarkColor: AppColors.primary,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? AppColors.primary : AppColors.textPrimary,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      label: 'Other Condition Notes (Optional)',
                      hint: 'e.g. Back cover missing screw, frame dent on left side',
                      controller: _conditionNotesController,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Accessories Received Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.devices_other_rounded, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Accessories Received', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _availableAccessories.map((acc) {
                        final isSelected = _selectedAccessories.contains(acc);
                        return FilterChip(
                          label: Text(acc),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedAccessories.add(acc);
                              } else {
                                _selectedAccessories.remove(acc);
                              }
                            });
                          },
                          selectedColor: AppColors.accent.withOpacity(0.2),
                          checkmarkColor: AppColors.accent,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? AppColors.accent : AppColors.textPrimary,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      label: 'Accessories Notes (Optional)',
                      hint: 'e.g. Samsung 25W charger provided without cable',
                      controller: _accessoriesNotesController,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Secure Passcode & Delivery Date Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.lock_outline_rounded, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Security & Delivery Schedule', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Lock Type Selector
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.password_rounded, size: 15),
                              SizedBox(width: 4),
                              Text('PIN / Password', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                          selected: !_isPatternMode,
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _isPatternMode = false;
                                if (PatternHelper.isPattern(_pinPasscodeController.text)) {
                                  _pinPasscodeController.clear();
                                }
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.pattern_rounded, size: 15),
                              SizedBox(width: 4),
                              Text('Pattern Lock', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                          selected: _isPatternMode,
                          onSelected: (val) {
                            if (val) {
                              setState(() => _isPatternMode = true);
                              if (_patternPoints.isEmpty) {
                                _openPatternDialog();
                              }
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (!_isPatternMode) ...[
                      TextField(
                        controller: _pinPasscodeController,
                        obscureText: _obscurePin,
                        decoration: InputDecoration(
                          labelText: 'PIN / Password (Optional)',
                          hintText: 'e.g. 1234 or device password',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          prefixIcon: const Icon(Icons.lock_rounded, color: AppColors.accent),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility, color: AppColors.textMuted),
                            onPressed: () => setState(() => _obscurePin = !_obscurePin),
                          ),
                        ),
                      ),
                    ] else ...[
                      if (_patternPoints.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Row(
                            children: [
                              PatternPreviewWidget(
                                dimension: 85,
                                pattern: _patternPoints,
                                lineColor: Colors.amber.shade900,
                                activeDotColor: Colors.amber.shade900,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Pattern Set (${_patternPoints.length} dots)',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      PatternHelper.toReadableString(_patternPoints),
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        InkWell(
                                          onTap: _openPatternDialog,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: Colors.amber.shade400),
                                            ),
                                            child: Text('Redraw', style: TextStyle(color: Colors.amber.shade900, fontSize: 11, fontWeight: FontWeight.bold)),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        InkWell(
                                          onTap: () {
                                            setState(() {
                                              _patternPoints.clear();
                                              _pinPasscodeController.clear();
                                            });
                                          },
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                            child: Text('Clear', style: TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        InkWell(
                          onTap: _openPatternDialog,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.primary, width: 1.2),
                              borderRadius: BorderRadius.circular(10),
                              color: AppColors.primary.withOpacity(0.04),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.pattern_rounded, color: AppColors.primary, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'Tap to Draw Customer Pattern Lock',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        // 1. Date Received (Default Today, selectable past/present/future)
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _dateReceived,
                                firstDate: DateTime(2020),
                                lastDate: DateTime.now().add(const Duration(days: 30)),
                              );
                              if (picked != null) {
                                setState(() => _dateReceived = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.calendar_today_rounded, color: AppColors.primary, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Received Date *',
                                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                                        ),
                                        Text(
                                          '${_dateReceived.day}/${_dateReceived.month}/${_dateReceived.year}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // 2. Expected Delivery Date
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _expectedDeliveryDate ?? DateTime.now().add(const Duration(days: 1)),
                                firstDate: DateTime(2020),
                                lastDate: DateTime.now().add(const Duration(days: 90)),
                              );
                              if (picked != null) {
                                setState(() => _expectedDeliveryDate = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.event_rounded, color: AppColors.primary, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Expected Delivery',
                                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                                        ),
                                        Text(
                                          _expectedDeliveryDate != null
                                              ? '${_expectedDeliveryDate!.day}/${_expectedDeliveryDate!.month}/${_expectedDeliveryDate!.year}'
                                              : 'Set Date',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: _expectedDeliveryDate != null ? AppColors.textPrimary : AppColors.textMuted,
                                            fontWeight: _expectedDeliveryDate != null ? FontWeight.bold : FontWeight.normal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _expectedDeliveryTime ?? TimeOfDay.now(),
                        );
                        if (picked != null) {
                          setState(() {
                            _expectedDeliveryDate ??= DateTime.now();
                            _expectedDeliveryTime = picked;
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade400),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.access_time_rounded, color: AppColors.primary, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Expected Delivery Time (Optional — for same-day delivery)',
                                    style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                                  ),
                                  Text(
                                    _expectedDeliveryTime != null
                                        ? _expectedDeliveryTime!.format(context)
                                        : 'Set Delivery Time (e.g. 5:30 PM)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _expectedDeliveryTime != null ? AppColors.textPrimary : AppColors.textMuted,
                                      fontWeight: _expectedDeliveryTime != null ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_expectedDeliveryTime != null)
                              InkWell(
                                onTap: () => setState(() => _expectedDeliveryTime = null),
                                child: const Padding(
                                  padding: EdgeInsets.all(4.0),
                                  child: Icon(Icons.close_rounded, size: 16, color: AppColors.textMuted),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5b. Repair & Customer Photos Card (3 Photos)
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.add_a_photo_outlined, color: AppColors.primary, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Repair & Customer Photos',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.grey.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('3 Photos', style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Attach mobile front, back condition photos and live customer photo',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Slot 1: Mobile Front Photo
                    _buildPhotoSlot(
                      title: '1. Mobile Front Photo',
                      subtitle: 'Front screen condition & display scratches',
                      icon: Icons.smartphone_rounded,
                      file: _frontPhotoFile,
                      onPick: () => _showPhotoPickerSheet('front'),
                      onRemove: () => setState(() => _frontPhotoFile = null),
                      activeColor: AppColors.primary,
                    ),

                    // Slot 2: Mobile Back Photo
                    _buildPhotoSlot(
                      title: '2. Mobile Back Photo',
                      subtitle: 'Rear body, back panel & camera condition',
                      icon: Icons.flip_to_back_rounded,
                      file: _backPhotoFile,
                      onPick: () => _showPhotoPickerSheet('back'),
                      onRemove: () => setState(() => _backPhotoFile = null),
                      activeColor: Colors.deepPurple,
                    ),

                    // Slot 3: Customer Live Photo
                    _buildPhotoSlot(
                      title: '3. Customer Live Photo',
                      subtitle: 'Click live photo when customer hands over or receives mobile',
                      icon: Icons.person_pin_circle_rounded,
                      file: _customerPhotoFile,
                      onPick: () => _showPhotoPickerSheet('customer'),
                      onRemove: () => setState(() => _customerPhotoFile = null),
                      activeColor: Colors.teal,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 6. Cost Estimation & Advance Payment Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.payments_outlined, color: AppColors.accent, size: 20),
                        SizedBox(width: 8),
                        Text('Estimate & Advance Payment', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: CustomTextField(
                            label: 'Estimated Cost (\u20B9)',
                            hint: '0.00',
                            controller: _estimatedCostController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: CustomTextField(
                            label: 'Advance Paid (\u20B9)',
                            hint: '0.00',
                            controller: _advancePaymentController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Advance Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
                          title: 'Select Advance Payment Method',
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
                          prefixIcon: const Icon(Icons.payments_rounded, color: AppColors.primary),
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
                      label: 'Payment Note (Optional)',
                      hint: 'e.g., UPI ref, GPay/PhonePe note, advance note',
                      controller: _paymentNotesController,
                      prefixIcon: Icons.note_alt_outlined,
                    ),
                    if ((double.tryParse(_estimatedCostController.text.trim()) ?? 0.0) >
                        (double.tryParse(_advancePaymentController.text.trim()) ?? 0.0)) ...[
                      const SizedBox(height: 12),
                      PaymentDueDatePickerField(
                        selectedDate: _paymentDueDate,
                        onChanged: (val) => setState(() => _paymentDueDate = val),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 7. Internal & Customer Notes Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Additional Notes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    const SizedBox(height: 12),
                    CustomTextField(
                      label: 'Customer Notes (Visible on Job Card)',
                      hint: 'Special instructions for customer',
                      controller: _customerNotesController,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      label: 'Internal Technician Notes (Shop Only)',
                      hint: 'Private notes for technician',
                      controller: _internalNotesController,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

                            // 8. Include Warranty Card
              CustomCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.shield_outlined, color: AppColors.primary, size: 22),
                            SizedBox(width: 8),
                            Text('Include Warranty', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                          ],
                        ),
                        Switch.adaptive(
                          value: _addWarrantyOnCreate,
                          onChanged: (val) => setState(() => _addWarrantyOnCreate = val),
                          activeColor: AppColors.primary,
                        ),
                      ],
                    ),
                    if (_addWarrantyOnCreate) ...[
                      const SizedBox(height: 12),
                      const Text('Warranty Duration', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          {'label': '7 Days', 'days': 7},
                          {'label': '15 Days', 'days': 15},
                          {'label': '30 Days (1 Mo)', 'days': 30},
                          {'label': '90 Days (3 Mo)', 'days': 90},
                          {'label': '180 Days (6 Mo)', 'days': 180},
                          {'label': '365 Days (1 Yr)', 'days': 365},
                        ].map((p) {
                          final days = p['days'] as int;
                          final isSelected = _selectedWarrantyDays == days;
                          return ChoiceChip(
                            label: Text(p['label'] as String),
                            selected: isSelected,
                            onSelected: (selected) {
                              if (selected) setState(() => _selectedWarrantyDays = days);
                            },
                            selectedColor: AppColors.primary.withOpacity(0.2),
                            checkmarkColor: AppColors.primary,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? AppColors.primary : AppColors.textPrimary,
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Quick Auto-Fill Presets:',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                          ),
                          if (_warrantyTermsController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () => setState(() => _warrantyTermsController.clear()),
                              child: const Text('Clear', style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _warrantyPresets.map((preset) {
                          final isSelected = _warrantyTermsController.text.trim() == preset['text'];
                          return ActionChip(
                            label: Text(
                              preset['label']!,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected ? Colors.white : AppColors.primary,
                              ),
                            ),
                            backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withOpacity(0.08),
                            side: BorderSide(color: isSelected ? AppColors.primary : AppColors.primary.withOpacity(0.25)),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                            onPressed: () {
                              setState(() {
                                _warrantyTermsController.text = preset['text']!;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      CustomTextField(
                        label: 'Warranty Terms / Coverage (Optional)',
                        hint: 'e.g. Display & Touch Repair Warranty',
                        controller: _warrantyTermsController,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              CustomButton(
                text: 'Save Repair & Generate Job Card',
                isLoading: _isSubmitting,
                onPressed: _submitRepair,
                icon: Icons.build_circle_rounded,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
