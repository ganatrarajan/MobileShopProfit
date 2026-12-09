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

class SaleItem {
  final int? id;
  final int? saleId;
  final int? inventoryItemId;
  final String productName;
  final String itemType; // mobile, accessory, product, service, other
  final String? brand;
  final String? model;
  final String? imei1;
  final String? imei2;
  final String? serialNumber;
  final int quantity;
  final double unitPrice;
  final double discount;
  final double taxAmount;
  final double taxRate;
  final String taxType; // exclusive, inclusive
  final double cgstAmount;
  final double sgstAmount;
  final double igstAmount;
  final double? costPrice;
  final double total;

  SaleItem({
    this.id,
    this.saleId,
    this.inventoryItemId,
    required this.productName,
    this.itemType = 'product',
    this.brand,
    this.model,
    this.imei1,
    this.imei2,
    this.serialNumber,
    this.quantity = 1,
    required this.unitPrice,
    this.discount = 0.0,
    this.taxAmount = 0.0,
    this.taxRate = 0.0,
    this.taxType = 'exclusive',
    this.cgstAmount = 0.0,
    this.sgstAmount = 0.0,
    this.igstAmount = 0.0,
    this.costPrice,
    double? total,
  }) : total = total ?? ((quantity * unitPrice) - discount + (taxType == 'inclusive' ? 0.0 : taxAmount));

  SaleItem copyWith({
    int? id,
    int? saleId,
    int? inventoryItemId,
    String? productName,
    String? itemType,
    String? brand,
    String? model,
    String? imei1,
    String? imei2,
    String? serialNumber,
    int? quantity,
    double? unitPrice,
    double? discount,
    double? taxAmount,
    double? taxRate,
    String? taxType,
    double? cgstAmount,
    double? sgstAmount,
    double? igstAmount,
    double? costPrice,
    double? total,
  }) {
    return SaleItem(
      id: id ?? this.id,
      saleId: saleId ?? this.saleId,
      inventoryItemId: inventoryItemId ?? this.inventoryItemId,
      productName: productName ?? this.productName,
      itemType: itemType ?? this.itemType,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      imei1: imei1 ?? this.imei1,
      imei2: imei2 ?? this.imei2,
      serialNumber: serialNumber ?? this.serialNumber,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      discount: discount ?? this.discount,
      taxAmount: taxAmount ?? this.taxAmount,
      taxRate: taxRate ?? this.taxRate,
      taxType: taxType ?? this.taxType,
      cgstAmount: cgstAmount ?? this.cgstAmount,
      sgstAmount: sgstAmount ?? this.sgstAmount,
      igstAmount: igstAmount ?? this.igstAmount,
      costPrice: costPrice ?? this.costPrice,
      total: total,
    );
  }

  factory SaleItem.fromJson(Map<String, dynamic> json) {
    return SaleItem(
      id: _parseNullableInt(json['id']),
      saleId: _parseNullableInt(json['sale_id']),
      inventoryItemId: _parseNullableInt(json['inventory_item_id']),
      productName: json['product_name']?.toString() ?? '',
      itemType: json['item_type']?.toString() ?? 'product',
      brand: json['brand']?.toString(),
      model: json['model']?.toString(),
      imei1: json['imei_1']?.toString(),
      imei2: json['imei_2']?.toString(),
      serialNumber: json['serial_number']?.toString(),
      quantity: _parseInt(json['quantity'], defaultValue: 1),
      unitPrice: _parseDouble(json['unit_price']),
      discount: _parseDouble(json['discount']),
      taxAmount: _parseDouble(json['tax_amount']),
      taxRate: _parseDouble(json['tax_rate']),
      taxType: json['tax_type']?.toString() ?? 'exclusive',
      cgstAmount: _parseDouble(json['cgst_amount']),
      sgstAmount: _parseDouble(json['sgst_amount']),
      igstAmount: _parseDouble(json['igst_amount']),
      costPrice: json['cost_price'] != null ? _parseDouble(json['cost_price']) : null,
      total: _parseDouble(json['total']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (saleId != null) 'sale_id': saleId,
      if (inventoryItemId != null) 'inventory_item_id': inventoryItemId,
      'product_name': productName,
      'item_type': itemType,
      'brand': brand,
      'model': model,
      'imei_1': imei1,
      'imei_2': imei2,
      'serial_number': serialNumber,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount': discount,
      'tax_amount': taxAmount,
      'tax_rate': taxRate,
      'tax_type': taxType,
      'cgst_amount': cgstAmount,
      'sgst_amount': sgstAmount,
      'igst_amount': igstAmount,
      'cost_price': costPrice,
      'total': total,
    };
  }
}

class SalePayment {
  final int id;
  final int shopId;
  final int saleId;
  final double amount;
  final String paymentMethod; // cash, upi, card, bank_transfer, other
  final String? paymentDate;
  final String? notes;
  final int? createdBy;
  final String? creatorName;
  final String? createdAt;

  SalePayment({
    required this.id,
    required this.shopId,
    required this.saleId,
    required this.amount,
    required this.paymentMethod,
    this.paymentDate,
    this.notes,
    this.createdBy,
    this.creatorName,
    this.createdAt,
  });

  factory SalePayment.fromJson(Map<String, dynamic> json) {
    return SalePayment(
      id: _parseInt(json['id']),
      shopId: _parseInt(json['shop_id']),
      saleId: _parseInt(json['sale_id']),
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
      'sale_id': saleId,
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

class Sale {
  final int id;
  final int shopId;
  final String saleType; // quick, regular
  final int? customerId;
  final String? customerName;
  final String? customerMobile;
  final int? deviceId;
  final String invoiceNumber;
  final String saleDate;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double taxRate;
  final String taxType; // exclusive, inclusive
  final bool isInterState;
  final double cgstAmount;
  final double sgstAmount;
  final double igstAmount;
  final double grandTotal;
  final double amountPaid;
  final double amountDue;
  final String paymentStatus; // paid, partially_paid, due
  final String? paymentDueDate;
  final String? notes;
  final int? createdBy;
  final String? creatorName;
  final String? creatorRole;
  final String? creatorSignatureUrl;
  final Customer? customer;
  final Device? device;
  final List<SaleItem> items;
  final List<SalePayment> payments;
  final Warranty? warranty;
  final String? createdAt;
  final String? updatedAt;
  final double? rawTotalCost;
  final double? rawNetProfit;

  double get totalDiscount {
    double itemDiscounts = 0.0;
    for (final item in items) {
      itemDiscounts += item.discount;
    }
    return discount + itemDiscounts;
  }

  /// Total purchase cost of items sold in this sale
  double get totalCost {
    if (rawTotalCost != null && rawTotalCost! > 0) return rawTotalCost!;
    double sum = 0.0;
    for (final item in items) {
      if (item.costPrice != null && item.costPrice! > 0) {
        sum += (item.costPrice! * item.quantity);
      }
    }
    return sum;
  }

  /// Realized Net Profit based strictly on amountPaid - totalCost
  double get netProfit {
    if (amountPaid <= 0) return 0.0;
    final cost = totalCost;
    if (amountPaid <= cost) return 0.0;
    return amountPaid - cost;
  }

  /// Expected Net Profit when invoice is fully paid
  double get expectedNetProfit {
    return grandTotal - totalCost;
  }

  /// Profit Margin % = (netProfit / amountPaid) * 100
  double get profitMarginPercent {
    if (amountPaid <= 0 || netProfit <= 0) return 0.0;
    return (netProfit / amountPaid) * 100;
  }

  bool get isQuickSale => saleType == 'quick';

  Sale({
    required this.id,
    required this.shopId,
    this.saleType = 'regular',
    this.customerId,
    this.customerName,
    this.customerMobile,
    this.deviceId,
    required this.invoiceNumber,
    required this.saleDate,
    required this.subtotal,
    this.discount = 0.0,
    this.taxAmount = 0.0,
    this.taxRate = 0.0,
    this.taxType = 'exclusive',
    this.isInterState = false,
    this.cgstAmount = 0.0,
    this.sgstAmount = 0.0,
    this.igstAmount = 0.0,
    required this.grandTotal,
    this.amountPaid = 0.0,
    required this.amountDue,
    required this.paymentStatus,
    this.paymentDueDate,
    this.notes,
    this.createdBy,
    this.creatorName,
    this.creatorRole,
    this.creatorSignatureUrl,
    this.customer,
    this.device,
    this.items = const [],
    this.payments = const [],
    this.warranty,
    this.createdAt,
    this.updatedAt,
    this.rawTotalCost,
    this.rawNetProfit,
  });

  Sale copyWith({
    int? id,
    int? shopId,
    String? saleType,
    int? customerId,
    String? customerName,
    String? customerMobile,
    int? deviceId,
    String? invoiceNumber,
    String? saleDate,
    double? subtotal,
    double? discount,
    double? taxAmount,
    double? taxRate,
    String? taxType,
    bool? isInterState,
    double? cgstAmount,
    double? sgstAmount,
    double? igstAmount,
    double? grandTotal,
    double? amountPaid,
    double? amountDue,
    String? paymentStatus,
    String? paymentDueDate,
    String? notes,
    int? createdBy,
    String? creatorName,
    String? creatorRole,
    String? creatorSignatureUrl,
    Customer? customer,
    Device? device,
    List<SaleItem>? items,
    List<SalePayment>? payments,
    Warranty? warranty,
    String? createdAt,
    String? updatedAt,
    double? rawTotalCost,
    double? rawNetProfit,
  }) {
    return Sale(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      saleType: saleType ?? this.saleType,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerMobile: customerMobile ?? this.customerMobile,
      deviceId: deviceId ?? this.deviceId,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      saleDate: saleDate ?? this.saleDate,
      subtotal: subtotal ?? this.subtotal,
      discount: discount ?? this.discount,
      taxAmount: taxAmount ?? this.taxAmount,
      taxRate: taxRate ?? this.taxRate,
      taxType: taxType ?? this.taxType,
      isInterState: isInterState ?? this.isInterState,
      cgstAmount: cgstAmount ?? this.cgstAmount,
      sgstAmount: sgstAmount ?? this.sgstAmount,
      igstAmount: igstAmount ?? this.igstAmount,
      grandTotal: grandTotal ?? this.grandTotal,
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentDueDate: paymentDueDate ?? this.paymentDueDate,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      creatorName: creatorName ?? this.creatorName,
      creatorRole: creatorRole ?? this.creatorRole,
      creatorSignatureUrl: creatorSignatureUrl ?? this.creatorSignatureUrl,
      customer: customer ?? this.customer,
      device: device ?? this.device,
      items: items ?? this.items,
      payments: payments ?? this.payments,
      warranty: warranty ?? this.warranty,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rawTotalCost: rawTotalCost ?? this.rawTotalCost,
      rawNetProfit: rawNetProfit ?? this.rawNetProfit,
    );
  }

  factory Sale.fromJson(Map<String, dynamic> json) {
    return Sale(
      id: _parseInt(json['id']),
      shopId: _parseInt(json['shop_id']),
      saleType: json['sale_type']?.toString() ?? 'regular',
      customerId: _parseNullableInt(json['customer_id']),
      customerName: json['customer_name']?.toString(),
      customerMobile: json['customer_mobile']?.toString(),
      deviceId: _parseNullableInt(json['device_id']),
      invoiceNumber: json['invoice_number']?.toString() ?? '',
      saleDate: json['sale_date']?.toString() ?? '',
      subtotal: _parseDouble(json['subtotal']),
      discount: _parseDouble(json['discount']),
      taxAmount: _parseDouble(json['tax_amount']),
      taxRate: _parseDouble(json['tax_rate']),
      taxType: json['tax_type']?.toString() ?? 'exclusive',
      isInterState: json['is_inter_state'] == true || json['is_inter_state'] == 1 || json['is_inter_state']?.toString() == '1',
      cgstAmount: _parseDouble(json['cgst_amount']),
      sgstAmount: _parseDouble(json['sgst_amount']),
      igstAmount: _parseDouble(json['igst_amount']),
      grandTotal: _parseDouble(json['grand_total']),
      amountPaid: _parseDouble(json['amount_paid']),
      amountDue: _parseDouble(json['amount_due']),
      paymentStatus: json['payment_status']?.toString() ?? 'due',
      paymentDueDate: json['payment_due_date']?.toString(),
      notes: json['notes']?.toString(),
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
      items: json['items'] != null && json['items'] is List
          ? (json['items'] as List).map((i) => SaleItem.fromJson(i as Map<String, dynamic>)).toList()
          : [],
      payments: json['payments'] != null && json['payments'] is List
          ? (json['payments'] as List).map((p) => SalePayment.fromJson(p as Map<String, dynamic>)).toList()
          : [],
      warranty: json['warranty'] != null && json['warranty'] is Map<String, dynamic>
          ? Warranty.fromJson(json['warranty'] as Map<String, dynamic>)
          : null,
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      rawTotalCost: json['total_cost'] != null ? _parseDouble(json['total_cost']) : null,
      rawNetProfit: json['net_profit'] != null ? _parseDouble(json['net_profit']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shop_id': shopId,
      'customer_id': customerId,
      'device_id': deviceId,
      'invoice_number': invoiceNumber,
      'sale_date': saleDate,
      'subtotal': subtotal,
      'discount': discount,
      'tax_amount': taxAmount,
      'tax_rate': taxRate,
      'tax_type': taxType,
      'is_inter_state': isInterState,
      'cgst_amount': cgstAmount,
      'sgst_amount': sgstAmount,
      'igst_amount': igstAmount,
      'grand_total': grandTotal,
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'payment_status': paymentStatus,
      'payment_due_date': paymentDueDate,
      'notes': notes,
      'created_by': createdBy,
      'creator_name': creatorName,
      'creator_role': creatorRole,
      'creator_signature_url': creatorSignatureUrl,
      'customer': customer?.toJson(),
      'device': device?.toJson(),
      'items': items.map((i) => i.toJson()).toList(),
      'payments': payments.map((p) => p.toJson()).toList(),
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
