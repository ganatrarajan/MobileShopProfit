double _parseDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString()) ?? 0.0;
}

int _parseInt(dynamic val) {
  if (val == null) return 0;
  if (val is int) return val;
  if (val is num) return val.toInt();
  return int.tryParse(val.toString()) ?? 0;
}

class FinancialOverview {
  final double totalSales;
  final double invoiceSales;
  final double salesProfit;
  final double usedMobileSales;
  final double usedMobileProfit;
  final double repairEarnings;
  final double totalPurchases;
  final double totalExpenses;
  final double netProfit;
  final double cashCollected;
  final double cashPaidPurchases;
  final double cashPaidExpenses;
  final double netCashRemaining;

  FinancialOverview({
    required this.totalSales,
    this.invoiceSales = 0.0,
    this.salesProfit = 0.0,
    this.usedMobileSales = 0.0,
    this.usedMobileProfit = 0.0,
    required this.repairEarnings,
    required this.totalPurchases,
    required this.totalExpenses,
    required this.netProfit,
    required this.cashCollected,
    required this.cashPaidPurchases,
    required this.cashPaidExpenses,
    required this.netCashRemaining,
  });

  factory FinancialOverview.fromJson(Map<String, dynamic> json) {
    return FinancialOverview(
      totalSales: _parseDouble(json['total_sales']),
      invoiceSales: _parseDouble(json['invoice_sales']),
      salesProfit: _parseDouble(json['sales_profit'] ?? json['salesNetProfit']),
      usedMobileSales: _parseDouble(json['used_mobile_sales']),
      usedMobileProfit: _parseDouble(json['used_mobile_profit']),
      repairEarnings: _parseDouble(json['repair_earnings'] ?? json['total_repairs'] ?? json['repairs_revenue']),
      totalPurchases: _parseDouble(json['total_purchases']),
      totalExpenses: _parseDouble(json['total_expenses']),
      netProfit: _parseDouble(json['net_profit']),
      cashCollected: _parseDouble(json['cash_collected']),
      cashPaidPurchases: _parseDouble(json['cash_paid_purchases']),
      cashPaidExpenses: _parseDouble(json['cash_paid_expenses']),
      netCashRemaining: _parseDouble(json['net_cash_remaining']),
    );
  }
}

class SalesSummary {
  final double totalSales;
  final double totalCollected;
  final double totalDue;
  final double totalCost;
  final double netProfit;
  final double profitMargin;
  final int totalCount;
  final int regularSalesCount;
  final int quickSalesCount;
  final double allTimeDues;

  SalesSummary({
    required this.totalSales,
    required this.totalCollected,
    required this.totalDue,
    this.totalCost = 0.0,
    this.netProfit = 0.0,
    this.profitMargin = 0.0,
    required this.totalCount,
    required this.regularSalesCount,
    required this.quickSalesCount,
    required this.allTimeDues,
  });

  factory SalesSummary.fromJson(Map<String, dynamic> json) {
    return SalesSummary(
      totalSales: _parseDouble(json['total_sales']),
      totalCollected: _parseDouble(json['total_collected']),
      totalDue: _parseDouble(json['total_due']),
      totalCost: _parseDouble(json['total_cost']),
      netProfit: _parseDouble(json['net_profit']),
      profitMargin: _parseDouble(json['profit_margin']),
      totalCount: _parseInt(json['total_count']),
      regularSalesCount: _parseInt(json['regular_sales_count']),
      quickSalesCount: _parseInt(json['quick_sales_count']),
      allTimeDues: _parseDouble(json['all_time_dues']),
    );
  }
}

class PurchaseSummary {
  final double totalPurchases;
  final double totalPaid;
  final double totalOutstanding;
  final int totalCount;
  final double allTimeVendorDues;

  PurchaseSummary({
    required this.totalPurchases,
    required this.totalPaid,
    required this.totalOutstanding,
    required this.totalCount,
    required this.allTimeVendorDues,
  });

  factory PurchaseSummary.fromJson(Map<String, dynamic> json) {
    return PurchaseSummary(
      totalPurchases: _parseDouble(json['total_purchases']),
      totalPaid: _parseDouble(json['total_paid']),
      totalOutstanding: _parseDouble(json['total_outstanding']),
      totalCount: _parseInt(json['total_count']),
      allTimeVendorDues: _parseDouble(json['all_time_vendor_dues']),
    );
  }
}

class RepairSummary {
  final int activeRepairsCount;
  final int readyCount;
  final int waitingCustomerCount;
  final int waitingPartsCount;
  final int totalRepairsCount;
  final double totalEarnings;
  final double totalDue;
  final double partsCost;
  final double technicianCost;
  final double netProfit;
  final int allTimeActiveCount;

  RepairSummary({
    required this.activeRepairsCount,
    required this.readyCount,
    required this.waitingCustomerCount,
    required this.waitingPartsCount,
    required this.totalRepairsCount,
    required this.totalEarnings,
    required this.totalDue,
    this.partsCost = 0.0,
    this.technicianCost = 0.0,
    this.netProfit = 0.0,
    this.allTimeActiveCount = 0,
  });

  factory RepairSummary.fromJson(Map<String, dynamic> json) {
    return RepairSummary(
      activeRepairsCount: _parseInt(json['active_repairs_count']),
      readyCount: _parseInt(json['ready_count']),
      waitingCustomerCount: _parseInt(json['waiting_customer_count']),
      waitingPartsCount: _parseInt(json['waiting_parts_count']),
      totalRepairsCount: _parseInt(json['total_repairs_count']),
      totalEarnings: _parseDouble(json['total_earnings'] ?? json['total_revenue'] ?? json['earnings'] ?? json['total_collected'] ?? json['total_amount']),
      totalDue: _parseDouble(json['total_due'] ?? json['due_amount'] ?? json['outstanding'] ?? json['pending_due']),
      partsCost: _parseDouble(json['parts_cost']),
      technicianCost: _parseDouble(json['technician_cost']),
      netProfit: _parseDouble(json['net_profit']),
      allTimeActiveCount: _parseInt(json['all_time_active_count']),
    );
  }
}

class InventorySummary {
  final int totalItems;
  final int lowStockCount;
  final int outOfStockCount;
  final double totalStockValue;

  InventorySummary({
    required this.totalItems,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.totalStockValue,
  });

  factory InventorySummary.fromJson(Map<String, dynamic> json) {
    return InventorySummary(
      totalItems: _parseInt(json['total_items']),
      lowStockCount: _parseInt(json['low_stock_count']),
      outOfStockCount: _parseInt(json['out_of_stock_count']),
      totalStockValue: _parseDouble(json['total_stock_value']),
    );
  }
}

class TopExpenseCategory {
  final String name;
  final double amount;

  TopExpenseCategory({required this.name, required this.amount});

  factory TopExpenseCategory.fromJson(Map<String, dynamic> json) {
    return TopExpenseCategory(
      name: json['name']?.toString() ?? 'Other',
      amount: _parseDouble(json['amount']),
    );
  }
}

class ExpenseSummary {
  final double totalExpensesSum;
  final TopExpenseCategory? topCategory;

  ExpenseSummary({
    required this.totalExpensesSum,
    this.topCategory,
  });

  factory ExpenseSummary.fromJson(Map<String, dynamic> json) {
    return ExpenseSummary(
      totalExpensesSum: _parseDouble(json['total_expenses_sum']),
      topCategory: json['top_category'] != null && json['top_category'] is Map<String, dynamic>
          ? TopExpenseCategory.fromJson(Map<String, dynamic>.from(json['top_category']))
          : null,
    );
  }
}

class UsedMobileSummary {
  final int soldCount;
  final double totalSales;
  final double totalProfit;
  final double totalCost;
  final int inStockCount;
  final double inStockInvestment;
  final double profitMargin;

  UsedMobileSummary({
    this.soldCount = 0,
    this.totalSales = 0.0,
    this.totalProfit = 0.0,
    this.totalCost = 0.0,
    this.inStockCount = 0,
    this.inStockInvestment = 0.0,
    this.profitMargin = 0.0,
  });

  factory UsedMobileSummary.fromJson(Map<String, dynamic> json) {
    final sales = _parseDouble(json['total_sales'] ?? json['total_sale_revenue']);
    final profit = _parseDouble(json['total_profit'] ?? json['total_profit_earned']);
    final margin = json['profit_margin'] != null
        ? _parseDouble(json['profit_margin'])
        : (sales > 0 && profit > 0 ? ((profit / sales) * 100) : 0.0);

    return UsedMobileSummary(
      soldCount: _parseInt(json['sold_count']),
      totalSales: sales,
      totalProfit: profit,
      totalCost: _parseDouble(json['total_cost']),
      inStockCount: _parseInt(json['in_stock_count']),
      inStockInvestment: _parseDouble(json['in_stock_investment']),
      profitMargin: margin,
    );
  }
}

class AttentionItem {
  final String type;
  final String title;
  final String subtitle;
  final int? count;
  final double? amount;
  final String actionRoute;
  final String filter;

  AttentionItem({
    required this.type,
    required this.title,
    required this.subtitle,
    this.count,
    this.amount,
    required this.actionRoute,
    required this.filter,
  });

  factory AttentionItem.fromJson(Map<String, dynamic> json) {
    return AttentionItem(
      type: json['type']?.toString() ?? 'general',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      count: json['count'] != null ? _parseInt(json['count']) : null,
      amount: json['amount'] != null ? _parseDouble(json['amount']) : null,
      actionRoute: json['action_route']?.toString() ?? 'dashboard',
      filter: json['filter']?.toString() ?? 'all',
    );
  }
}

class PaymentReminderItem {
  final String type; // 'sale' or 'repair'
  final int id;
  final String referenceNumber;
  final String customerName;
  final String? customerPhone;
  final String? deviceName;
  final double totalAmount;
  final double amountPaid;
  final double amountDue;
  final String paymentDueDate;
  final String urgency; // 'overdue', 'today', 'tomorrow'
  final int daysDiff;

  PaymentReminderItem({
    required this.type,
    required this.id,
    required this.referenceNumber,
    required this.customerName,
    this.customerPhone,
    this.deviceName,
    required this.totalAmount,
    required this.amountPaid,
    required this.amountDue,
    required this.paymentDueDate,
    required this.urgency,
    required this.daysDiff,
  });

  factory PaymentReminderItem.fromJson(Map<String, dynamic> json) {
    return PaymentReminderItem(
      type: json['type']?.toString() ?? 'sale',
      id: _parseInt(json['id']),
      referenceNumber: json['reference_number']?.toString() ?? '',
      customerName: json['customer_name']?.toString() ?? 'Customer',
      customerPhone: json['customer_phone']?.toString(),
      deviceName: json['device_name']?.toString(),
      totalAmount: _parseDouble(json['total_amount']),
      amountPaid: _parseDouble(json['amount_paid']),
      amountDue: _parseDouble(json['amount_due']),
      paymentDueDate: json['payment_due_date']?.toString() ?? '',
      urgency: json['urgency']?.toString() ?? 'today',
      daysDiff: _parseInt(json['days_diff']),
    );
  }
}

class RecentActivityItem {
  final String type; // sale, purchase, repair, expense, stock
  final String title;
  final String subtitle;
  final double amount;
  final String time;

  RecentActivityItem({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.time,
  });

  factory RecentActivityItem.fromJson(Map<String, dynamic> json) {
    return RecentActivityItem(
      type: json['type']?.toString() ?? 'sale',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      amount: _parseDouble(json['amount']),
      time: json['time']?.toString() ?? '',
    );
  }
}

class DashboardData {
  final String period;
  final String startDate;
  final String endDate;
  final bool isEmptyShop;
  final String shopName;
  final String ownerName;
  final String? logoUrl;
  final int daysRemaining;
  final bool isExpiringSoon;
  final FinancialOverview financialOverview;
  final SalesSummary sales;
  final PurchaseSummary purchases;
  final RepairSummary repairs;
  final InventorySummary inventory;
  final ExpenseSummary expenses;
  final UsedMobileSummary usedMobiles;
  final List<AttentionItem> attention;
  final List<PaymentReminderItem> paymentReminders;
  final List<RecentActivityItem> recentActivity;
  final Map<String, dynamic>? discountBanner;

  DashboardData({
    required this.period,
    required this.startDate,
    required this.endDate,
    required this.isEmptyShop,
    this.shopName = 'Mobile Repair Shop',
    this.ownerName = 'Shop Owner',
    this.logoUrl,
    this.daysRemaining = 999,
    this.isExpiringSoon = false,
    required this.financialOverview,
    required this.sales,
    required this.purchases,
    required this.repairs,
    required this.inventory,
    required this.expenses,
    required this.usedMobiles,
    required this.attention,
    this.paymentReminders = const [],
    required this.recentActivity,
    this.discountBanner,
  });

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> dataMap = (json.containsKey('data') && json['data'] is Map<String, dynamic>)
        ? json['data']
        : json;

    final dateRange = json['date_range'] is Map ? json['date_range'] : {};

    List attList = dataMap['attention'] is List ? dataMap['attention'] : [];
    List remList = dataMap['payment_reminders'] is List ? dataMap['payment_reminders'] : [];
    List actList = dataMap['recent_activity'] is List ? dataMap['recent_activity'] : [];

    final String sName = (json['shop_name'] ??
            dataMap['shop_name'] ??
            (json['shop'] is Map ? json['shop']['name'] : null) ??
            (dataMap['shop'] is Map ? dataMap['shop']['name'] : null) ??
            (json['shop'] is Map ? json['shop']['shop_name'] : null) ??
            (dataMap['shop'] is Map ? dataMap['shop']['shop_name'] : null))
        ?.toString() ??
        '';

    final String oName = (json['owner_name'] ??
            dataMap['owner_name'] ??
            (json['shop'] is Map ? json['shop']['owner_name'] : null) ??
            (dataMap['shop'] is Map ? dataMap['shop']['owner_name'] : null) ??
            (json['user'] is Map ? json['user']['name'] : null) ??
            (dataMap['user'] is Map ? dataMap['user']['name'] : null))
        ?.toString() ??
        '';

    final String? lUrl = (json['logo_url'] ??
            dataMap['logo_url'] ??
            json['logo_path'] ??
            dataMap['logo_path'] ??
            (json['shop'] is Map ? (json['shop']['logo_url'] ?? json['shop']['logo_path'] ?? json['shop']['logo']) : null) ??
            (dataMap['shop'] is Map ? (dataMap['shop']['logo_url'] ?? dataMap['shop']['logo_path'] ?? dataMap['shop']['logo']) : null))
        ?.toString();

    final int dRemaining = _parseInt(dataMap['days_remaining'] ?? json['days_remaining'] ?? 999);
    final bool expiring = (dataMap['is_expiring_soon'] == true || dRemaining <= 10);

    final salesObj = SalesSummary.fromJson(Map<String, dynamic>.from(dataMap['sales'] ?? {}));
    final purchasesObj = PurchaseSummary.fromJson(Map<String, dynamic>.from(dataMap['purchases'] ?? {}));
    final expensesObj = ExpenseSummary.fromJson(Map<String, dynamic>.from(dataMap['expenses'] ?? {}));
    final repairsObj = RepairSummary.fromJson(Map<String, dynamic>.from(dataMap['repairs'] ?? {}));
    final usedMobilesObj = UsedMobileSummary.fromJson(Map<String, dynamic>.from(dataMap['used_mobiles'] ?? {}));

    FinancialOverview finOverview;
    if (dataMap['financial_overview'] != null && dataMap['financial_overview'] is Map<String, dynamic>) {
      final finMap = Map<String, dynamic>.from(dataMap['financial_overview']);
      final repEarn = _parseDouble(finMap['repair_earnings'] ?? finMap['total_repairs'] ?? repairsObj.totalEarnings);
      final rawSales = _parseDouble(finMap['total_sales']);
      final rawNetProfit = _parseDouble(finMap['net_profit']);

      final calcNetProfit = (finMap.containsKey('repair_earnings') || finMap.containsKey('total_repairs'))
          ? rawNetProfit
          : (rawSales + repEarn - purchasesObj.totalPurchases - expensesObj.totalExpensesSum);

      finOverview = FinancialOverview(
        totalSales: rawSales,
        invoiceSales: _parseDouble(finMap['invoice_sales']),
        salesProfit: _parseDouble(finMap['sales_profit'] ?? salesObj.netProfit),
        usedMobileSales: _parseDouble(finMap['used_mobile_sales']),
        usedMobileProfit: _parseDouble(finMap['used_mobile_profit']),
        repairEarnings: repEarn,
        totalPurchases: purchasesObj.totalPurchases,
        totalExpenses: expensesObj.totalExpensesSum,
        netProfit: calcNetProfit,
        cashCollected: _parseDouble(finMap['cash_collected']),
        cashPaidPurchases: purchasesObj.totalPaid,
        cashPaidExpenses: expensesObj.totalExpensesSum,
        netCashRemaining: _parseDouble(finMap['net_cash_remaining']),
      );
    } else {
      final repEarn = repairsObj.totalEarnings;
      final nProfit = salesObj.totalSales + repEarn - purchasesObj.totalPurchases - expensesObj.totalExpensesSum;
      final cRem = salesObj.totalCollected + repEarn - purchasesObj.totalPaid - expensesObj.totalExpensesSum;
      finOverview = FinancialOverview(
        totalSales: salesObj.totalSales,
        invoiceSales: salesObj.totalSales,
        salesProfit: salesObj.netProfit,
        usedMobileSales: usedMobilesObj.totalSales,
        usedMobileProfit: usedMobilesObj.totalProfit,
        repairEarnings: repEarn,
        totalPurchases: purchasesObj.totalPurchases,
        totalExpenses: expensesObj.totalExpensesSum,
        netProfit: nProfit,
        cashCollected: salesObj.totalCollected,
        cashPaidPurchases: purchasesObj.totalPaid,
        cashPaidExpenses: expensesObj.totalExpensesSum,
        netCashRemaining: cRem,
      );
    }

    final bool emptyCheck = (json['is_empty_shop'] == true) ||
        (salesObj.totalCount == 0 &&
            repairsObj.totalRepairsCount == 0 &&
            purchasesObj.totalCount == 0 &&
            usedMobilesObj.soldCount == 0 &&
            usedMobilesObj.inStockCount == 0 &&
            finOverview.totalSales == 0 &&
            finOverview.repairEarnings == 0 &&
            finOverview.netProfit == 0);

    final Map<String, dynamic>? dBanner = (dataMap['discount_banner'] is Map)
        ? Map<String, dynamic>.from(dataMap['discount_banner'])
        : ((json['discount_banner'] is Map) ? Map<String, dynamic>.from(json['discount_banner']) : null);

    return DashboardData(
      period: json['period']?.toString() ?? 'this_month',
      startDate: dateRange['start_date']?.toString() ?? '',
      endDate: dateRange['end_date']?.toString() ?? '',
      isEmptyShop: emptyCheck,
      shopName: sName.isNotEmpty ? sName : 'Mobile Repair Shop',
      ownerName: oName.isNotEmpty ? oName : 'Shop Owner',
      logoUrl: lUrl,
      daysRemaining: dRemaining,
      isExpiringSoon: expiring,
      financialOverview: finOverview,
      sales: salesObj,
      purchases: purchasesObj,
      repairs: repairsObj,
      inventory: InventorySummary.fromJson(Map<String, dynamic>.from(dataMap['inventory'] ?? {})),
      expenses: expensesObj,
      usedMobiles: usedMobilesObj,
      attention: attList.map((a) => AttentionItem.fromJson(Map<String, dynamic>.from(a))).toList(),
      paymentReminders: remList.map((r) => PaymentReminderItem.fromJson(Map<String, dynamic>.from(r))).toList(),
      recentActivity: actList.map((a) => RecentActivityItem.fromJson(Map<String, dynamic>.from(a))).toList(),
      discountBanner: dBanner,
    );
  }
}
