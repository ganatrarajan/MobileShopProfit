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

class CashRegisterSession {
  final int id;
  final String registerDate;
  final String status; // open, closed
  final double openingCash;
  final double openingOnline;
  final double? expectedClosingCash;
  final double? actualClosingCash;
  final double? cashDifference;
  final Map<String, int> denominations;
  final String? closingNotes;

  CashRegisterSession({
    required this.id,
    required this.registerDate,
    required this.status,
    required this.openingCash,
    required this.openingOnline,
    this.expectedClosingCash,
    this.actualClosingCash,
    this.cashDifference,
    this.denominations = const {},
    this.closingNotes,
  });

  factory CashRegisterSession.fromJson(Map<String, dynamic> json) {
    final rawDenom = json['denominations'];
    final Map<String, int> denomMap = {};
    if (rawDenom is Map) {
      rawDenom.forEach((k, v) {
        denomMap[k.toString()] = _toInt(v);
      });
    }
    return CashRegisterSession(
      id: _toInt(json['id']),
      registerDate: json['register_date']?.toString() ?? '',
      status: json['status']?.toString() ?? 'open',
      openingCash: _toDouble(json['opening_cash']),
      openingOnline: _toDouble(json['opening_online']),
      expectedClosingCash: json['expected_closing_cash'] != null ? _toDouble(json['expected_closing_cash']) : null,
      actualClosingCash: json['actual_closing_cash'] != null ? _toDouble(json['actual_closing_cash']) : null,
      cashDifference: json['cash_difference'] != null ? _toDouble(json['cash_difference']) : null,
      denominations: denomMap,
      closingNotes: json['closing_notes']?.toString(),
    );
  }
}

class CashTimelineEntry {
  final String id;
  final int? transactionId;
  final int? entityId;
  final bool isManual;
  final String source;
  final String title;
  final String? subtitle;
  final String mode; // cash, online
  final String methodLabel;
  final String direction; // in, out
  final double amount;
  final String? notes;
  final String? timestamp;

  CashTimelineEntry({
    required this.id,
    this.transactionId,
    this.entityId,
    required this.isManual,
    required this.source,
    required this.title,
    this.subtitle,
    required this.mode,
    required this.methodLabel,
    required this.direction,
    required this.amount,
    this.notes,
    this.timestamp,
  });

  factory CashTimelineEntry.fromJson(Map<String, dynamic> json) {
    return CashTimelineEntry(
      id: json['id']?.toString() ?? '',
      transactionId: json['transaction_id'] != null ? _toInt(json['transaction_id']) : null,
      entityId: json['entity_id'] != null ? _toInt(json['entity_id']) : null,
      isManual: json['is_manual'] == true,
      source: json['source']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString(),
      mode: json['mode']?.toString() ?? 'cash',
      methodLabel: json['method_label']?.toString() ?? 'CASH',
      direction: json['direction']?.toString() ?? 'in',
      amount: _toDouble(json['amount']),
      notes: json['notes']?.toString(),
      timestamp: json['timestamp']?.toString(),
    );
  }
}

class CashRegisterSummary {
  final String date;
  final CashRegisterSession? session;
  final bool isOpened;
  final bool isClosed;
  final double suggestedOpeningCash;
  final double openingCash;
  final double openingOnline;
  final double cashIn;
  final double cashOut;
  final double expectedCash;
  final double onlineIn;
  final double onlineOut;
  final double netOnline;
  final double totalIn;
  final double totalOut;
  final double netTotalBalance;
  final List<CashTimelineEntry> timeline;

  CashRegisterSummary({
    required this.date,
    this.session,
    required this.isOpened,
    required this.isClosed,
    required this.suggestedOpeningCash,
    required this.openingCash,
    required this.openingOnline,
    required this.cashIn,
    required this.cashOut,
    required this.expectedCash,
    required this.onlineIn,
    required this.onlineOut,
    required this.netOnline,
    required this.totalIn,
    required this.totalOut,
    required this.netTotalBalance,
    required this.timeline,
  });

  factory CashRegisterSummary.fromJson(Map<String, dynamic> json) {
    final rawList = json['timeline'] is List ? json['timeline'] as List : [];
    return CashRegisterSummary(
      date: json['date']?.toString() ?? '',
      session: json['session'] is Map ? CashRegisterSession.fromJson(Map<String, dynamic>.from(json['session'])) : null,
      isOpened: json['is_opened'] == true,
      isClosed: json['is_closed'] == true,
      suggestedOpeningCash: _toDouble(json['suggested_opening_cash']),
      openingCash: _toDouble(json['opening_cash']),
      openingOnline: _toDouble(json['opening_online']),
      cashIn: _toDouble(json['cash_in']),
      cashOut: _toDouble(json['cash_out']),
      expectedCash: _toDouble(json['expected_cash']),
      onlineIn: _toDouble(json['online_in']),
      onlineOut: _toDouble(json['online_out']),
      netOnline: _toDouble(json['net_online']),
      totalIn: _toDouble(json['total_in']),
      totalOut: _toDouble(json['total_out']),
      netTotalBalance: _toDouble(json['net_total_balance']),
      timeline: rawList.map((e) => CashTimelineEntry.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}

class CashHistoryResponse {
  final List<CashRegisterSession> sessions;
  final int currentPage;
  final int lastPage;
  final int total;

  CashHistoryResponse({
    required this.sessions,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });
}
