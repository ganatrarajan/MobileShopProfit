import '../../../core/utils/date_helper.dart';
import '../../warranty/models/warranty.dart';
import '../../customer/models/customer.dart';
import '../../device/models/device.dart';

double _parseDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val) ?? 0.0;
  return 0.0;
}

int _parseInt(dynamic val, {int defaultValue = 0}) {
  if (val == null) return defaultValue;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? (double.tryParse(val)?.toInt() ?? defaultValue);
  return defaultValue;
}

int? _parseNullableInt(dynamic val) {
  if (val == null) return null;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val);
  return null;
}

List<String> _parseListString(dynamic val) {
  if (val == null) return [];
  if (val is List) {
    return val.map((e) => e.toString()).toList();
  }
  return [];
}

class RepairPart {
  final int id;
  final int repairId;
  final int? inventoryItemId;
  final String partName;
  final int quantity;
  final double? costPrice;
  final double sellingPrice;
  final String? notes;
  final String? createdAt;

  RepairPart({
    required this.id,
    required this.repairId,
    this.inventoryItemId,
    required this.partName,
    this.quantity = 1,
    this.costPrice,
    this.sellingPrice = 0.0,
    this.notes,
    this.createdAt,
  });

  factory RepairPart.fromJson(Map<String, dynamic> json) {
    return RepairPart(
      id: _parseInt(json['id']),
      repairId: _parseInt(json['repair_id']),
      inventoryItemId: json['inventory_item_id'] != null ? _parseInt(json['inventory_item_id']) : null,
      partName: json['part_name']?.toString() ?? '',
      quantity: _parseInt(json['quantity'], defaultValue: 1),
      costPrice: json['cost_price'] != null ? _parseDouble(json['cost_price']) : null,
      sellingPrice: _parseDouble(json['selling_price']),
      notes: json['notes']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'repair_id': repairId,
      'part_name': partName,
      'quantity': quantity,
      if (costPrice != null) 'cost_price': costPrice,
      'selling_price': sellingPrice,
      if (notes != null) 'notes': notes,
    };
  }
}

class RepairPayment {
  final int id;
  final int shopId;
  final int repairId;
  final double amount;
  final String paymentMethod;
  final String? paymentDate;
  final String? notes;
  final int? createdBy;
  final String? creatorName;
  final String? createdAt;

  RepairPayment({
    required this.id,
    required this.shopId,
    required this.repairId,
    required this.amount,
    required this.paymentMethod,
    this.paymentDate,
    this.notes,
    this.createdBy,
    this.creatorName,
    this.createdAt,
  });

  factory RepairPayment.fromJson(Map<String, dynamic> json) {
    return RepairPayment(
      id: _parseInt(json['id']),
      shopId: _parseInt(json['shop_id']),
      repairId: _parseInt(json['repair_id']),
      amount: _parseDouble(json['amount']),
      paymentMethod: json['payment_method']?.toString() ?? 'cash',
      paymentDate: json['payment_date']?.toString(),
      notes: json['notes']?.toString(),
      createdBy: _parseNullableInt(json['created_by']),
      creatorName: json['creator_name']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shop_id': shopId,
      'repair_id': repairId,
      'amount': amount,
      'payment_method': paymentMethod,
      'payment_date': paymentDate,
      'notes': notes,
      'created_by': createdBy,
      'creator_name': creatorName,
      'created_at': createdAt,
    };
  }
}

class Repair {
  final int id;
  final int shopId;
  final int customerId;
  final int deviceId;
  final int? technicianId;
  final String? technicianName;
  final double technicianEarning;
  final double technicianPaidAmount;
  final double technicianPayable;
  final double shopShare;
  final String technicianPaymentStatus;
  final String jobNumber;
  final String dateReceived;
  final String? expectedDeliveryDate;
  final String? expectedDeliveryTime;
  final String? deliveredDate;
  final String problemDescription;
  final List<String> deviceCondition;
  final String? conditionNotes;
  final List<String> accessoriesReceived;
  final String? accessoriesNotes;
  final String? pinPasscode;
  final String? devicePhoto; // Front photo of device
  final String? devicePhotoBack; // Back photo of device
  final String? customerPhoto; // Live photo of customer
  final double estimatedCost;
  final double finalCost;
  final double labourCost;
  final double amountPaid;
  final double amountDue;
  final String? paymentDueDate;
  final String repairStatus; // received, diagnosing, waiting_customer, waiting_parts, repairing, ready, delivered, cancelled
  final String? customerNotes;
  final String? internalNotes;
  final int? createdBy;
  final String? creatorName;
  final String? creatorRole;
  final String? creatorSignatureUrl;
  final Customer? customer;
  final Device? device;
  final List<RepairPart> parts;
  final List<RepairPayment> payments;
  final Warranty? warranty;
  final double? apiNetProfit;
  final String? createdAt;
  final String? updatedAt;

  Repair({
    required this.id,
    required this.shopId,
    required this.customerId,
    required this.deviceId,
    this.technicianId,
    this.technicianName,
    this.technicianEarning = 0.0,
    this.technicianPaidAmount = 0.0,
    this.technicianPayable = 0.0,
    this.shopShare = 0.0,
    this.technicianPaymentStatus = 'unassigned',
    required this.jobNumber,
    required this.dateReceived,
    this.expectedDeliveryDate,
    this.expectedDeliveryTime,
    this.deliveredDate,
    required this.problemDescription,
    this.deviceCondition = const [],
    this.conditionNotes,
    this.accessoriesReceived = const [],
    this.accessoriesNotes,
    this.pinPasscode,
    this.devicePhoto,
    this.devicePhotoBack,
    this.customerPhoto,
    this.estimatedCost = 0.0,
    this.finalCost = 0.0,
    this.labourCost = 0.0,
    this.amountPaid = 0.0,
    required this.amountDue,
    this.paymentDueDate,
    this.repairStatus = 'received',
    this.customerNotes,
    this.internalNotes,
    this.createdBy,
    this.creatorName,
    this.creatorRole,
    this.creatorSignatureUrl,
    this.customer,
    this.device,
    this.parts = const [],
    this.payments = const [],
    this.warranty,
    this.apiNetProfit,
    this.createdAt,
    this.updatedAt,
  });

  double get netCost {
    if (finalCost > 0) return finalCost;
    if (estimatedCost > 0) return estimatedCost;
    if (amountDue > 0 || amountPaid > 0) return amountDue + amountPaid;
    return 0.0;
  }

  /// Total cost price of parts used in this repair
  double get partsCostTotal {
    if (parts.isEmpty) return 0.0;
    return parts.fold(0.0, (sum, part) {
      final cost = (part.costPrice != null && part.costPrice! > 0)
          ? part.costPrice!
          : part.sellingPrice;
      return sum + (cost * part.quantity);
    });
  }

  /// Total customer-facing selling price of parts
  double get partsSellingTotal {
    if (parts.isEmpty) return 0.0;
    return parts.fold(0.0, (sum, part) => sum + (part.sellingPrice * part.quantity));
  }

  /// Payout/earning for the technician
  double get technicianCost => technicianEarning;

  /// Realized Net Profit = Actual Amount Received (amountPaid) - Parts Cost - Technician Earning
  double get netProfit {
    if (amountPaid <= 0) return 0.0;
    if (apiNetProfit != null && apiNetProfit! > 0) {
      return apiNetProfit!;
    }
    final profit = amountPaid - partsCostTotal - technicianCost;
    return profit > 0 ? profit : 0.0;
  }

  /// Expected Profit if full bill is collected
  double get expectedNetProfit {
    final revenue = netCost;
    final profit = revenue - partsCostTotal - technicianCost;
    return profit > 0 ? profit : 0.0;
  }

  /// Profit margin percentage based on actual received amount
  double get profitMarginPercent {
    if (amountPaid <= 0) return 0.0;
    return (netProfit / amountPaid) * 100.0;
  }

  /// Quick readable summary of parts used
  String get partsSummary {
    if (parts.isEmpty) return 'Labour only';
    if (parts.length == 1) return parts.first.partName;
    return '${parts.first.partName} +${parts.length - 1} more';
  }

  factory Repair.fromJson(Map<String, dynamic> json) {
    return Repair(
      id: _parseInt(json['id']),
      shopId: _parseInt(json['shop_id']),
      customerId: _parseInt(json['customer_id']),
      deviceId: _parseInt(json['device_id']),
      technicianId: _parseNullableInt(json['technician_id']),
      technicianName: json['technician_name']?.toString() ?? (json['technician'] is Map ? json['technician']['name']?.toString() : null),
      technicianEarning: _parseDouble(json['technician_earning']),
      technicianPaidAmount: _parseDouble(json['technician_paid_amount']),
      technicianPayable: _parseDouble(json['technician_payable']),
      shopShare: _parseDouble(json['shop_share']),
      technicianPaymentStatus: json['technician_payment_status']?.toString() ?? 'unassigned',
      jobNumber: json['job_number']?.toString() ?? '',
      dateReceived: json['date_received']?.toString() ?? '',
      expectedDeliveryDate: json['expected_delivery_date']?.toString(),
      expectedDeliveryTime: json['expected_delivery_time']?.toString(),
      deliveredDate: json['delivered_date']?.toString(),
      problemDescription: json['problem_description']?.toString() ?? '',
      deviceCondition: _parseListString(json['device_condition']),
      conditionNotes: json['condition_notes']?.toString(),
      accessoriesReceived: _parseListString(json['accessories_received']),
      accessoriesNotes: json['accessories_notes']?.toString(),
      pinPasscode: json['pin_passcode']?.toString(),
      devicePhoto: json['device_photo']?.toString() ?? json['device_photo_front']?.toString() ?? json['photo']?.toString(),
      devicePhotoBack: json['device_photo_back']?.toString(),
      customerPhoto: json['customer_photo']?.toString(),
      estimatedCost: _parseDouble(json['estimated_cost']),
      finalCost: _parseDouble(json['final_cost']),
      labourCost: _parseDouble(json['labour_cost']),
      amountPaid: _parseDouble(json['amount_paid']),
      amountDue: _parseDouble(json['amount_due']),
      paymentDueDate: json['payment_due_date']?.toString(),
      repairStatus: json['repair_status']?.toString() ?? 'received',
      customerNotes: json['customer_notes']?.toString(),
      internalNotes: json['internal_notes']?.toString(),
      createdBy: _parseNullableInt(json['created_by']),
      creatorName: json['creator_name']?.toString(),
      creatorRole: json['creator_role']?.toString(),
      creatorSignatureUrl: json['creator_signature_url']?.toString(),
      customer: json['customer'] != null && json['customer'] is Map<String, dynamic>
          ? Customer.fromJson(json['customer'])
          : null,
      device: json['device'] != null && json['device'] is Map<String, dynamic>
          ? Device.fromJson(json['device'])
          : null,
      parts: json['parts'] != null && json['parts'] is List
          ? (json['parts'] as List).map((p) => RepairPart.fromJson(p as Map<String, dynamic>)).toList()
          : [],
      payments: json['payments'] != null && json['payments'] is List
          ? (json['payments'] as List).map((p) => RepairPayment.fromJson(p as Map<String, dynamic>)).toList()
          : [],
      warranty: json['warranty'] != null && json['warranty'] is Map<String, dynamic>
          ? Warranty.fromJson(json['warranty'] as Map<String, dynamic>)
          : null,
      apiNetProfit: json['net_profit'] != null ? _parseDouble(json['net_profit']) : null,
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shop_id': shopId,
      'customer_id': customerId,
      'device_id': deviceId,
      if (technicianId != null) 'technician_id': technicianId,
      if (technicianName != null) 'technician_name': technicianName,
      'job_number': jobNumber,
      'date_received': dateReceived,
      'expected_delivery_date': expectedDeliveryDate,
      if (expectedDeliveryTime != null) 'expected_delivery_time': expectedDeliveryTime,
      'delivered_date': deliveredDate,
      'problem_description': problemDescription,
      'device_condition': deviceCondition,
      'condition_notes': conditionNotes,
      'accessories_received': accessoriesReceived,
      'accessories_notes': accessoriesNotes,
      'pin_passcode': pinPasscode,
      if (devicePhoto != null) 'device_photo': devicePhoto,
      if (devicePhotoBack != null) 'device_photo_back': devicePhotoBack,
      if (customerPhoto != null) 'customer_photo': customerPhoto,
      'estimated_cost': estimatedCost,
      'final_cost': finalCost,
      'labour_cost': labourCost,
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'payment_due_date': paymentDueDate,
      'repair_status': repairStatus,
      'customer_notes': customerNotes,
      'internal_notes': internalNotes,
      'created_by': createdBy,
      'creator_name': creatorName,
      'creator_role': creatorRole,
      'creator_signature_url': creatorSignatureUrl,
      'customer': customer?.toJson(),
      'device': device?.toJson(),
      'parts': parts.map((p) => p.toJson()).toList(),
      'payments': payments.map((p) => p.toJson()).toList(),
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  Repair copyWith({
    int? id,
    int? shopId,
    int? customerId,
    int? deviceId,
    int? technicianId,
    String? technicianName,
    double? technicianEarning,
    double? technicianPaidAmount,
    double? technicianPayable,
    double? shopShare,
    String? technicianPaymentStatus,
    String? jobNumber,
    String? dateReceived,
    String? expectedDeliveryDate,
    String? expectedDeliveryTime,
    String? deliveredDate,
    String? problemDescription,
    List<String>? deviceCondition,
    String? conditionNotes,
    List<String>? accessoriesReceived,
    String? accessoriesNotes,
    String? pinPasscode,
    String? devicePhoto,
    String? devicePhotoBack,
    String? customerPhoto,
    double? estimatedCost,
    double? finalCost,
    double? labourCost,
    double? amountPaid,
    double? amountDue,
    String? paymentDueDate,
    String? repairStatus,
    String? customerNotes,
    String? internalNotes,
    int? createdBy,
    String? creatorName,
    String? creatorRole,
    String? creatorSignatureUrl,
    Customer? customer,
    Device? device,
    List<RepairPart>? parts,
    List<RepairPayment>? payments,
    Warranty? warranty,
    double? apiNetProfit,
    String? createdAt,
    String? updatedAt,
  }) {
    return Repair(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      customerId: customerId ?? this.customerId,
      deviceId: deviceId ?? this.deviceId,
      technicianId: technicianId ?? this.technicianId,
      technicianName: technicianName ?? this.technicianName,
      technicianEarning: technicianEarning ?? this.technicianEarning,
      technicianPaidAmount: technicianPaidAmount ?? this.technicianPaidAmount,
      technicianPayable: technicianPayable ?? this.technicianPayable,
      shopShare: shopShare ?? this.shopShare,
      technicianPaymentStatus: technicianPaymentStatus ?? this.technicianPaymentStatus,
      jobNumber: jobNumber ?? this.jobNumber,
      dateReceived: dateReceived ?? this.dateReceived,
      expectedDeliveryDate: expectedDeliveryDate ?? this.expectedDeliveryDate,
      expectedDeliveryTime: expectedDeliveryTime ?? this.expectedDeliveryTime,
      deliveredDate: deliveredDate ?? this.deliveredDate,
      problemDescription: problemDescription ?? this.problemDescription,
      deviceCondition: deviceCondition ?? this.deviceCondition,
      conditionNotes: conditionNotes ?? this.conditionNotes,
      accessoriesReceived: accessoriesReceived ?? this.accessoriesReceived,
      accessoriesNotes: accessoriesNotes ?? this.accessoriesNotes,
      pinPasscode: pinPasscode ?? this.pinPasscode,
      devicePhoto: devicePhoto ?? this.devicePhoto,
      devicePhotoBack: devicePhotoBack ?? this.devicePhotoBack,
      customerPhoto: customerPhoto ?? this.customerPhoto,
      estimatedCost: estimatedCost ?? this.estimatedCost,
      finalCost: finalCost ?? this.finalCost,
      labourCost: labourCost ?? this.labourCost,
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      paymentDueDate: paymentDueDate ?? this.paymentDueDate,
      repairStatus: repairStatus ?? this.repairStatus,
      customerNotes: customerNotes ?? this.customerNotes,
      internalNotes: internalNotes ?? this.internalNotes,
      createdBy: createdBy ?? this.createdBy,
      creatorName: creatorName ?? this.creatorName,
      creatorRole: creatorRole ?? this.creatorRole,
      creatorSignatureUrl: creatorSignatureUrl ?? this.creatorSignatureUrl,
      customer: customer ?? this.customer,
      device: device ?? this.device,
      parts: parts ?? this.parts,
      payments: payments ?? this.payments,
      warranty: warranty ?? this.warranty,
      apiNetProfit: apiNetProfit ?? this.apiNetProfit,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String? get formattedExpectedTime {
    final raw = expectedDeliveryTime?.trim();
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.length < 2) return raw;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return raw;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  String? get formattedExpectedDelivery {
    final date = expectedDeliveryDate?.trim();
    if (date == null || date.isEmpty) return null;
    final dateText = DateHelper.formatDate(date);
    final timeText = formattedExpectedTime;
    return timeText != null ? '$dateText, $timeText' : dateText;
  }
}
