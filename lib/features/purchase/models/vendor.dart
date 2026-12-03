import 'purchase_payment.dart';

double _toDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString()) ?? 0.0;
}

int _toInt(dynamic val) {
  if (val == null) return 0;
  if (val is int) return val;
  if (val is num) return val.toInt();
  return int.tryParse(val.toString()) ?? 0;
}

class VendorBalanceAdjustment {
  final int id;
  final String type; // opening, add_due, reduce_due, set
  final double amount;
  final double previousBalance;
  final double newBalance;
  final String? notes;
  final DateTime? createdAt;

  VendorBalanceAdjustment({
    required this.id,
    required this.type,
    required this.amount,
    required this.previousBalance,
    required this.newBalance,
    this.notes,
    this.createdAt,
  });

  factory VendorBalanceAdjustment.fromJson(Map<String, dynamic> json) {
    return VendorBalanceAdjustment(
      id: _toInt(json['id']),
      type: json['type']?.toString() ?? 'add_due',
      amount: _toDouble(json['amount']),
      previousBalance: _toDouble(json['previous_balance']),
      newBalance: _toDouble(json['new_balance']),
      notes: json['notes']?.toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}

class Vendor {
  final int id;
  final int shopId;
  final String name;
  final String phone;
  final String? email;
  final String? address;
  final String? gstNumber;
  final String? notes;
  final double openingBalance;
  final double totalPurchase;
  final double totalPaid;
  final double outstandingAmount;
  final int purchasesCount;
  final DateTime? createdAt;
  final List<VendorBalanceAdjustment> balanceAdjustments;
  final List<PurchasePayment> payments;

  Vendor({
    required this.id,
    required this.shopId,
    required this.name,
    required this.phone,
    this.email,
    this.address,
    this.gstNumber,
    this.notes,
    this.openingBalance = 0.0,
    this.totalPurchase = 0.0,
    this.totalPaid = 0.0,
    this.outstandingAmount = 0.0,
    this.purchasesCount = 0,
    this.createdAt,
    this.balanceAdjustments = const [],
    this.payments = const [],
  });

  factory Vendor.fromJson(Map<String, dynamic> json) {
    return Vendor(
      id: _toInt(json['id']),
      shopId: _toInt(json['shop_id']),
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString(),
      address: json['address']?.toString(),
      gstNumber: json['gst_number']?.toString(),
      notes: json['notes']?.toString(),
      openingBalance: _toDouble(json['opening_balance']),
      totalPurchase: _toDouble(json['total_purchase']),
      totalPaid: _toDouble(json['total_paid']),
      outstandingAmount: _toDouble(json['outstanding_amount']),
      purchasesCount: _toInt(json['purchases_count']),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      balanceAdjustments: (json['balance_adjustments'] is List)
          ? (json['balance_adjustments'] as List)
              .map((e) => VendorBalanceAdjustment.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList()
          : const [],
      payments: (json['payments'] is List)
          ? (json['payments'] as List)
              .map((e) => PurchasePayment.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shop_id': shopId,
      'name': name,
      'phone': phone,
      'email': email,
      'address': address,
      'gst_number': gstNumber,
      'notes': notes,
      'opening_balance': openingBalance,
    };
  }
}