<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Expense;
use App\Models\InventoryItem;
use App\Models\Purchase;
use App\Models\Repair;
use App\Models\Shop;
use App\Models\Sale;
use App\Models\StockMovement;
use App\Models\Technician;
use App\Models\UsedMobile;
use App\Models\Warranty;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

class DashboardController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        if ($user->role !== 'owner') {
            return response()->json([
                'success' => false,
                'message' => 'Only shop owners can access the financial summary dashboard.',
            ], 403);
        }

        $period = $request->input('period', 'this_month');
        $now = Carbon::now();

        // Calculate Date Range based on period
        if ($period === 'today') {
            $startDate = $now->copy()->startOfDay();
            $endDate = $now->copy()->endOfDay();
        } elseif ($period === 'yesterday') {
            $startDate = $now->copy()->subDay()->startOfDay();
            $endDate = $now->copy()->subDay()->endOfDay();
        } elseif ($period === 'this_week') {
            $startDate = $now->copy()->startOfWeek();
            $endDate = $now->copy()->endOfWeek();
        } elseif ($period === 'last_month') {
            $startDate = $now->copy()->subMonth()->startOfMonth();
            $endDate = $now->copy()->subMonth()->endOfMonth();
        } elseif ($period === 'this_year') {
            $startDate = $now->copy()->startOfYear();
            $endDate = $now->copy()->endOfYear();
        } elseif ($period === 'all_time') {
            $startDate = Carbon::create(2020, 1, 1)->startOfDay();
            $endDate = $now->copy()->endOfDay();
        } elseif ($period === 'custom' && $request->filled('start_date') && $request->filled('end_date')) {
            $startDate = Carbon::parse($request->input('start_date'))->startOfDay();
            $endDate = Carbon::parse($request->input('end_date'))->endOfDay();
        } else { // this_month (default)
            $startDate = $now->copy()->startOfMonth();
            $endDate = $now->copy()->endOfMonth();
        }

        $sDateStr = $startDate->format('Y-m-d');
        $eDateStr = $endDate->format('Y-m-d');
        $sDateTimeStr = $startDate->format('Y-m-d 00:00:00');
        $eDateTimeStr = $endDate->format('Y-m-d 23:59:59');

        // 1. Sales Aggregations
        $salesAgg = DB::table('sales')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->whereBetween('sale_date', [$sDateTimeStr, $eDateTimeStr])
            ->selectRaw('
                COALESCE(SUM(grand_total), 0) as total_sales,
                COALESCE(SUM(amount_paid), 0) as total_collected,
                COALESCE(SUM(amount_due), 0) as total_due,
                COUNT(*) as total_count,
                COALESCE(SUM(CASE WHEN sale_type = "regular" THEN 1 ELSE 0 END), 0) as regular_count,
                COALESCE(SUM(CASE WHEN sale_type = "quick" THEN 1 ELSE 0 END), 0) as quick_count
            ')->first();

        $totalSales = (float) ($salesAgg->total_sales ?? 0);
        $totalCollected = (float) ($salesAgg->total_collected ?? 0);
        $totalDue = (float) ($salesAgg->total_due ?? 0);
        $totalSalesCount = (int) ($salesAgg->total_count ?? 0);
        $regularSalesCount = (int) ($salesAgg->regular_count ?? 0);
        $quickSalesCount = (int) ($salesAgg->quick_count ?? 0);

        // Track all sales payments collected during this period (including collections on earlier invoices)
        $salePaymentsCollected = 0.0;
        if (Schema::hasTable('sale_payments')) {
            $salePaymentsCollected = (float) DB::table('sale_payments')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->whereBetween('payment_date', [$sDateTimeStr, $eDateTimeStr])
                ->sum('amount');
        }
        $effectiveSalesCollected = max($salePaymentsCollected, $totalCollected);

        // Total cost of items sold in this period
        $periodSaleIds = DB::table('sales')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->whereBetween('sale_date', [$sDateTimeStr, $eDateTimeStr])
            ->pluck('id');

        $totalSalesCost = 0.0;
        if (!empty($periodSaleIds) && count($periodSaleIds) > 0) {
            $totalSalesCost = (float) DB::table('sale_items')
                ->leftJoin('inventory_items', 'sale_items.inventory_item_id', '=', 'inventory_items.id')
                ->whereIn('sale_items.sale_id', $periodSaleIds)
                ->whereNull('sale_items.deleted_at')
                ->selectRaw('COALESCE(SUM(COALESCE(NULLIF(sale_items.cost_price, 0), inventory_items.purchase_price, 0) * sale_items.quantity), 0) as cost_sum')
                ->value('cost_sum');
        }

        $salesNetProfit = max(0.0, round($effectiveSalesCollected - $totalSalesCost, 2));

        // Total Dues Across All Time
        $allTimeDues = (float) DB::table('sales')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->where('payment_status', '!=', 'paid')
            ->sum('amount_due');

        // 2. Repair Aggregations for the selected date period ($sDateStr to $eDateStr)
        $repairsPeriodQuery = DB::table('repairs')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->whereBetween('date_received', [$sDateStr, $eDateStr]);

        $repairsAgg = (clone $repairsPeriodQuery)->selectRaw('
            COUNT(*) as total_count,
            COALESCE(SUM(CASE WHEN repair_status NOT IN ("delivered", "cancelled") THEN 1 ELSE 0 END), 0) as active_count,
            COALESCE(SUM(CASE WHEN repair_status = "ready" THEN 1 ELSE 0 END), 0) as ready_count,
            COALESCE(SUM(CASE WHEN repair_status = "pending_approval" THEN 1 ELSE 0 END), 0) as waiting_customer_count,
            COALESCE(SUM(CASE WHEN repair_status = "in_progress" THEN 1 ELSE 0 END), 0) as waiting_parts_count,
            COALESCE(SUM(CASE WHEN repair_status = "delivered" THEN 1 ELSE 0 END), 0) as delivered_count,
            COALESCE(SUM(CASE WHEN final_cost > 0 THEN final_cost ELSE estimated_cost END), 0) as total_repair_value,
            COALESCE(SUM(amount_paid), 0) as total_earnings,
            COALESCE(SUM(amount_due), 0) as total_due,
            COALESCE(SUM(technician_earning), 0) as total_technician_cost
        ')->first();

        $activeRepairsCount = (int) ($repairsAgg->active_count ?? 0);
        $readyRepairsCount = (int) ($repairsAgg->ready_count ?? 0);
        $waitingCustomerCount = (int) ($repairsAgg->waiting_customer_count ?? 0);
        $waitingPartsCount = (int) ($repairsAgg->waiting_parts_count ?? 0);
        $totalRepairsCount = (int) ($repairsAgg->total_count ?? 0);
        $totalRepairEarnings = (float) ($repairsAgg->total_earnings ?? 0);
        $totalRepairDue = (float) ($repairsAgg->total_due ?? 0);
        $totalRepairValue = (float) ($repairsAgg->total_repair_value ?? 0);
        $totalRepairTechCost = (float) ($repairsAgg->total_technician_cost ?? 0);

        // Calculate parts cost for repairs in this period
        $periodRepairIds = (clone $repairsPeriodQuery)->pluck('id');
        $totalRepairPartsCost = 0.0;
        if (!empty($periodRepairIds) && count($periodRepairIds) > 0) {
            $totalRepairPartsCost = (float) DB::table('repair_parts')
                ->whereIn('repair_id', $periodRepairIds)
                ->selectRaw('COALESCE(SUM(COALESCE(NULLIF(cost_price, 0), selling_price) * quantity), 0) as total_parts_cost')
                ->value('total_parts_cost');
        }

        // Payments collected on repairs during this date period
        $repairPaymentsCollected = (float) DB::table('repair_payments')
            ->where('shop_id', $shopId)
            ->whereBetween('payment_date', [$sDateStr . ' 00:00:00', $eDateStr . ' 23:59:59'])
            ->sum('amount');

        $effectiveRepairEarnings = max($repairPaymentsCollected, $totalRepairEarnings);
        $repairNetProfit = max(0.0, round($effectiveRepairEarnings - $totalRepairPartsCost - $totalRepairTechCost, 2));

        // 3. Inventory Aggregations
        $inventoryAgg = DB::table('inventory_items')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->selectRaw('
                COUNT(*) as total_items,
                COALESCE(SUM(CASE WHEN current_stock <= minimum_stock AND current_stock > 0 THEN 1 ELSE 0 END), 0) as low_stock_count,
                COALESCE(SUM(CASE WHEN current_stock <= 0 THEN 1 ELSE 0 END), 0) as out_of_stock_count,
                COALESCE(SUM(purchase_price * current_stock), 0) as total_stock_value
            ')->first();

        $totalItems = (int) ($inventoryAgg->total_items ?? 0);
        $lowStockCount = (int) ($inventoryAgg->low_stock_count ?? 0);
        $outOfStockCount = (int) ($inventoryAgg->out_of_stock_count ?? 0);
        $totalStockValue = (float) ($inventoryAgg->total_stock_value ?? 0);

        // 4. Expenses Aggregations
        $totalExpensesSum = (float) DB::table('expenses')
            ->where('shop_id', $shopId)
            ->whereNull('deleted_at')
            ->whereBetween('expense_date', [$sDateStr, $eDateStr])
            ->sum('amount');

        $topCategory = DB::table('expenses')
            ->join('expense_categories', 'expenses.category_id', '=', 'expense_categories.id')
            ->where('expenses.shop_id', $shopId)
            ->whereNull('expenses.deleted_at')
            ->whereBetween('expenses.expense_date', [$sDateStr, $eDateStr])
            ->select('expense_categories.name', DB::raw('SUM(expenses.amount) as total_amount'))
            ->groupBy('expense_categories.id', 'expense_categories.name')
            ->orderBy('total_amount', 'desc')
            ->first();

        // 5. Purchase Aggregations
        $totalPurchases = 0.0;
        $totalPurchasePaid = 0.0;
        $totalPurchaseOutstanding = 0.0;
        $totalPurchasesCount = 0;
        $allTimeVendorDues = 0.0;

        if (Schema::hasTable('purchases')) {
            $purchaseAgg = DB::table('purchases')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->whereBetween('purchase_date', [$sDateStr, $eDateStr])
                ->selectRaw('
                    COALESCE(SUM(grand_total), 0) as total_purchases,
                    COALESCE(SUM(amount_paid), 0) as total_paid,
                    COALESCE(SUM(outstanding_amount), 0) as total_outstanding,
                    COUNT(*) as total_count
                ')->first();

            $totalPurchases = (float) ($purchaseAgg->total_purchases ?? 0);
            $totalPurchasePaid = (float) ($purchaseAgg->total_paid ?? 0);
            $totalPurchaseOutstanding = (float) ($purchaseAgg->total_outstanding ?? 0);
            $totalPurchasesCount = (int) ($purchaseAgg->total_count ?? 0);
            $allTimeVendorDues = (float) DB::table('purchases')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->where('payment_status', '!=', 'paid')
                ->sum('outstanding_amount');
        }

        // 6. Used Mobiles Aggregations for the selected date period ($sDateStr to $eDateStr)
        $usedMobileSoldCount = 0;
        $usedMobileSales = 0.0;
        $usedMobileCost = 0.0;
        $usedMobileProfit = 0.0;
        $usedMobileInStockCount = 0;
        $usedMobileInStockInvestment = 0.0;

        if (Schema::hasTable('used_mobiles')) {
            $usedMobileSoldAgg = DB::table('used_mobiles')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->where('status', 'sold')
                ->whereBetween('sale_date', [$sDateStr, $eDateStr])
                ->selectRaw('
                    COUNT(*) as sold_count,
                    COALESCE(SUM(selling_price), 0) as total_sales,
                    COALESCE(SUM(total_cost), 0) as total_cost,
                    COALESCE(SUM(profit), 0) as total_profit
                ')->first();

            $usedMobileSoldCount = (int) ($usedMobileSoldAgg->sold_count ?? 0);
            $usedMobileSales = (float) ($usedMobileSoldAgg->total_sales ?? 0);
            $usedMobileCost = (float) ($usedMobileSoldAgg->total_cost ?? 0);
            $usedMobileProfit = (float) ($usedMobileSoldAgg->total_profit ?? 0);

            $usedMobileInStockAgg = DB::table('used_mobiles')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->where('status', 'in_stock')
                ->selectRaw('
                    COUNT(*) as in_stock_count,
                    COALESCE(SUM(total_cost), 0) as in_stock_investment
                ')->first();

            $usedMobileInStockCount = (int) ($usedMobileInStockAgg->in_stock_count ?? 0);
            $usedMobileInStockInvestment = (float) ($usedMobileInStockAgg->in_stock_investment ?? 0);
        }

        // 7. Expiring Warranties Count (within next 7 days, matching computed_status 'expiring_soon')
        $expiringWarrantiesCount = (int) Warranty::forShop($shopId)
            ->where('status', 'active')
            ->whereBetween('warranty_end_date', [$now->format('Y-m-d'), $now->copy()->addDays(7)->format('Y-m-d')])
            ->count();

        // 7. Attention Items Generation
        $attention = [];
        if ($outOfStockCount > 0) {
            $attention[] = [
                'type' => 'out_of_stock',
                'title' => "{$outOfStockCount} products out of stock",
                'subtitle' => 'Restock items to avoid lost sales',
                'count' => $outOfStockCount,
                'action_route' => 'inventory',
                'filter' => 'out_of_stock',
            ];
        }
        if ($lowStockCount > 0) {
            $attention[] = [
                'type' => 'low_stock',
                'title' => "{$lowStockCount} products low in stock",
                'subtitle' => 'Stock is running below minimum levels',
                'count' => $lowStockCount,
                'action_route' => 'inventory',
                'filter' => 'low_stock',
            ];
        }
        if ($readyRepairsCount > 0) {
            $attention[] = [
                'type' => 'ready_repair',
                'title' => "{$readyRepairsCount} repairs ready for delivery",
                'subtitle' => 'Notify customers to collect devices',
                'count' => $readyRepairsCount,
                'action_route' => 'repairs',
                'filter' => 'ready',
            ];
        }
        if ($allTimeDues > 0) {
            $attention[] = [
                'type' => 'customer_dues',
                'title' => "Rs. " . number_format($allTimeDues, 2) . " customer dues pending",
                'subtitle' => 'Collect unpaid balances on invoices',
                'amount' => $allTimeDues,
                'action_route' => 'sales',
                'filter' => 'due',
            ];
        }
        if ($allTimeVendorDues > 0) {
            $attention[] = [
                'type' => 'vendor_dues',
                'title' => "Rs. " . number_format($allTimeVendorDues, 2) . " vendor dues pending",
                'subtitle' => 'Unpaid balance on purchases',
                'amount' => $allTimeVendorDues,
                'action_route' => 'vendors',
                'filter' => 'vendor_dues',
            ];
        }
        if ($expiringWarrantiesCount > 0) {
            $attention[] = [
                'type' => 'expiring_warranty',
                'title' => "{$expiringWarrantiesCount} warranties expiring soon",
                'subtitle' => 'Expiring within next 7 days',
                'count' => $expiringWarrantiesCount,
                'action_route' => 'warranties',
                'filter' => 'expiring_soon',
            ];
        }

        // 8. Recent Activity Merged Stream
        $recentActivities = [];

        // Recent Sales
        $recentSales = Sale::forShop($shopId)->latest()->take(3)->get();
        foreach ($recentSales as $sale) {
            $recentActivities[] = [
                'type' => 'sale',
                'title' => $sale->sale_type === 'quick' ? 'Quick Sale' : "Invoice #{$sale->invoice_number}",
                'subtitle' => $sale->customer_name ?? ($sale->customer?->name ?? 'Walk-in Customer'),
                'amount' => (float) $sale->grand_total,
                'time' => $sale->created_at?->format('d M, h:i A') ?? $sale->sale_date->format('d M'),
                'raw_time' => $sale->created_at?->toIso8601String() ?? $sDateStr,
            ];
        }

        // Recent Purchases
        if (Schema::hasTable('purchases')) {
            $recentPurchases = Purchase::forShop($shopId)->with('vendor')->latest()->take(3)->get();
            foreach ($recentPurchases as $p) {
                $recentActivities[] = [
                    'type' => 'purchase',
                    'title' => "Purchase #{$p->purchase_number}",
                    'subtitle' => $p->vendor_name ?? ($p->vendor?->name ?? 'Vendor'),
                    'amount' => (float) $p->grand_total,
                    'time' => $p->created_at?->format('d M, h:i A') ?? $p->purchase_date->format('d M'),
                    'raw_time' => $p->created_at?->toIso8601String() ?? $sDateStr,
                ];
            }
        }

        // Recent Repairs
        $recentRepairs = Repair::forShop($shopId)->with(['device', 'customer'])->latest()->take(3)->get();
        foreach ($recentRepairs as $repair) {
            $deviceStr = ($repair->device?->brand || $repair->device?->model)
                ? trim("{$repair->device->brand} {$repair->device->model}")
                : ($repair->customer?->name ?? 'Mobile Device');
            $recentActivities[] = [
                'type' => 'repair',
                'title' => "Repair #".($repair->job_number ?? $repair->id),
                'subtitle' => $deviceStr,
                'amount' => (float) $repair->estimated_cost,
                'time' => $repair->created_at?->format('d M, h:i A') ?? '',
                'raw_time' => $repair->created_at?->toIso8601String() ?? $sDateStr,
            ];
        }

        // Recent Expenses
        $recentExpenses = Expense::forShop($shopId)->with('category')->latest()->take(3)->get();
        foreach ($recentExpenses as $exp) {
            $recentActivities[] = [
                'type' => 'expense',
                'title' => ($exp->category?->name ?? 'Expense'),
                'subtitle' => $exp->title,
                'amount' => (float) $exp->amount,
                'time' => $exp->created_at?->format('d M, h:i A') ?? $exp->expense_date->format('d M'),
                'raw_time' => $exp->created_at?->toIso8601String() ?? $sDateStr,
            ];
        }

        // Recent Sold Used Mobiles
        if (Schema::hasTable('used_mobiles')) {
            $recentUsedMobiles = DB::table('used_mobiles')
                ->where('shop_id', $shopId)
                ->whereNull('deleted_at')
                ->where('status', 'sold')
                ->orderByDesc('sale_date')
                ->take(3)
                ->get();

            foreach ($recentUsedMobiles as $um) {
                $recentActivities[] = [
                    'type' => 'used_mobile',
                    'title' => "Sold Used: {$um->brand} {$um->model}",
                    'subtitle' => $um->buyer_name ?: ($um->sale_invoice_number ?: 'Used Phone Sale'),
                    'amount' => (float) $um->selling_price,
                    'time' => $um->sale_date ? Carbon::parse($um->sale_date)->format('d M') : '',
                    'raw_time' => $um->sale_date ? Carbon::parse($um->sale_date)->toIso8601String() : $sDateStr,
                ];
            }
        }

        // Sort combined activities by raw_time desc and take top 6
        usort($recentActivities, function ($a, $b) {
            return strcmp($b['raw_time'], $a['raw_time']);
        });
        $recentActivities = array_slice($recentActivities, 0, 6);

        // 9. Truly Empty Shop Onboarding Check (lifetime check across all tables)
        $hasAnyAllTimeRecords = DB::table('sales')->where('shop_id', $shopId)->whereNull('deleted_at')->exists()
            || DB::table('repairs')->where('shop_id', $shopId)->whereNull('deleted_at')->exists()
            || DB::table('purchases')->where('shop_id', $shopId)->whereNull('deleted_at')->exists()
            || DB::table('inventory_items')->where('shop_id', $shopId)->whereNull('deleted_at')->exists()
            || DB::table('expenses')->where('shop_id', $shopId)->whereNull('deleted_at')->exists()
            || (Schema::hasTable('used_mobiles') && DB::table('used_mobiles')->where('shop_id', $shopId)->whereNull('deleted_at')->exists());

        $isEmptyShop = !$hasAnyAllTimeRecords;

        $shopObj = Shop::find($shopId);
        $subObj = \App\Models\Subscription::where('shop_id', $shopId)->latest()->first();
        $daysRemainingVal = 999;
        if ($subObj && $subObj->expiry_date) {
            $expiryDate = \Carbon\Carbon::parse($subObj->expiry_date);
            $daysRemainingVal = max(0, (int) ceil(now()->diffInDays($expiryDate, false)));
        }

        $shopNameVal = $shopObj ? $shopObj->name : "My Mobile Shop";
        $ownerNameVal = ($shopObj && $shopObj->user) ? $shopObj->user->name : ($user ? $user->name : "Shop Owner");

        $combinedSales = $totalSales + $usedMobileSales;
        $totalRevenue = $combinedSales + $repairNetProfit;
        $netProfit = round($salesNetProfit + $repairNetProfit + $usedMobileProfit, 2);
        $netCashRemaining = ($effectiveSalesCollected + $effectiveRepairEarnings + $usedMobileSales) - $totalPurchasePaid - $totalExpensesSum - $totalRepairPartsCost - $totalRepairTechCost;

        $discountBanner = null;
        if ($shopObj && $shopObj->hasActiveCustomDiscount()) {
            $discountBanner = [
                'has_discount' => true,
                'percent'      => $shopObj->custom_discount_percent ? (int) $shopObj->custom_discount_percent : null,
                'is_one_time'  => (bool) $shopObj->custom_discount_is_one_time,
                'note'         => $shopObj->custom_discount_note ?: ($shopObj->custom_discount_percent ? "{$shopObj->custom_discount_percent}% OFF Special Offer" : "Special Pricing Offer"),
                'valid_until'  => $shopObj->custom_discount_valid_until ? Carbon::parse($shopObj->custom_discount_valid_until)->format('d M Y') : null,
            ];
        }

        return response()->json([
            'success' => true,
            'period' => $period,
            'date_range' => [
                'start_date' => $sDateStr,
                'end_date' => $eDateStr,
            ],
            'is_empty_shop' => $isEmptyShop,
            'shop_name' => $shopNameVal,
            'owner_name' => $ownerNameVal,
            'days_remaining' => $daysRemainingVal,
            'is_expiring_soon' => ($daysRemainingVal <= 10),
            'discount_banner' => $discountBanner,
            'data' => [
                'shop_name' => $shopNameVal,
                'owner_name' => $ownerNameVal,
                'days_remaining' => $daysRemainingVal,
                'is_expiring_soon' => ($daysRemainingVal <= 10),
                'discount_banner' => $discountBanner,
                'financial_overview' => [
                    'total_sales' => round($combinedSales, 2),
                    'invoice_sales' => round($totalSales, 2),
                    'used_mobile_sales' => round($usedMobileSales, 2),
                    'used_mobile_profit' => round($usedMobileProfit, 2),
                    'used_mobile_cost' => round($usedMobileCost, 2),
                    'sales_cost' => round($totalSalesCost, 2),
                    'sales_profit' => round($salesNetProfit, 2),
                    'repair_earnings' => round($repairNetProfit, 2),
                    'raw_repair_income' => round($effectiveRepairEarnings, 2),
                    'repair_net_profit' => round($repairNetProfit, 2),
                    'total_purchases' => round($totalPurchases, 2),
                    'total_expenses' => round($totalExpensesSum, 2),
                    'net_profit' => round($netProfit, 2),
                    'cash_collected' => round($effectiveSalesCollected + $effectiveRepairEarnings + $usedMobileSales, 2),
                    'cash_paid_purchases' => round($totalPurchasePaid, 2),
                    'cash_paid_expenses' => round($totalExpensesSum, 2),
                    'net_cash_remaining' => round($netCashRemaining, 2),
                ],
                'sales' => [
                    'total_sales' => round($totalSales, 2),
                    'total_collected' => round($effectiveSalesCollected, 2),
                    'total_due' => round($totalDue, 2),
                    'total_cost' => round($totalSalesCost, 2),
                    'net_profit' => round($salesNetProfit, 2),
                    'profit_margin' => $effectiveSalesCollected > 0 && $salesNetProfit > 0 ? round(($salesNetProfit / $effectiveSalesCollected) * 100, 1) : 0,
                    'total_count' => $totalSalesCount,
                    'regular_sales_count' => $regularSalesCount,
                    'quick_sales_count' => $quickSalesCount,
                    'all_time_dues' => round($allTimeDues, 2),
                ],
                'purchases' => [
                    'total_purchases' => round($totalPurchases, 2),
                    'total_paid' => round($totalPurchasePaid, 2),
                    'total_outstanding' => round($totalPurchaseOutstanding, 2),
                    'total_count' => $totalPurchasesCount,
                    'all_time_vendor_dues' => round($allTimeVendorDues, 2),
                ],
                'repairs' => [
                    'active_repairs_count' => $activeRepairsCount,
                    'ready_count' => $readyRepairsCount,
                    'waiting_customer_count' => $waitingCustomerCount,
                    'waiting_parts_count' => $waitingPartsCount,
                    'total_repairs_count' => $totalRepairsCount,
                    'total_earnings' => round($effectiveRepairEarnings, 2),
                    'total_due' => round($totalRepairDue, 2),
                    'total_repair_value' => round($totalRepairValue, 2),
                    'parts_cost' => round($totalRepairPartsCost, 2),
                    'technician_cost' => round($totalRepairTechCost, 2),
                    'net_profit' => round($repairNetProfit, 2),
                    'all_time_active_count' => (int) DB::table('repairs')->where('shop_id', $shopId)->whereNull('deleted_at')->whereNotIn('repair_status', ['delivered', 'cancelled'])->count(),
                ],
                'inventory' => [
                    'total_items' => $totalItems,
                    'low_stock_count' => $lowStockCount,
                    'out_of_stock_count' => $outOfStockCount,
                    'total_stock_value' => round($totalStockValue, 2),
                ],
                'expenses' => [
                    'total_expenses_sum' => round($totalExpensesSum, 2),
                    'top_category' => $topCategory ? [
                        'name' => $topCategory->name,
                        'amount' => round((float) $topCategory->total_amount, 2),
                    ] : null,
                ],
                'technicians' => [
                    'total_technicians' => (int) Technician::forShop($shopId)->count(),
                    'active_technicians' => (int) Technician::forShop($shopId)->where('is_active', true)->count(),
                    'in_progress_jobs' => (int) Repair::forShop($shopId)->whereIn('repair_status', ['repairing', 'in_progress'])->whereNotNull('technician_id')->count(),
                    'pending_jobs' => (int) Repair::forShop($shopId)->whereIn('repair_status', ['received', 'diagnosing', 'waiting_customer', 'waiting_parts', 'pending_approval'])->whereNotNull('technician_id')->count(),
                    'completed_jobs' => (int) Repair::forShop($shopId)->whereIn('repair_status', ['ready', 'delivered'])->whereNotNull('technician_id')->count(),
                ],
                'used_mobiles' => [
                    'sold_count' => $usedMobileSoldCount,
                    'total_sales' => round($usedMobileSales, 2),
                    'total_cost' => round($usedMobileCost, 2),
                    'total_profit' => round($usedMobileProfit, 2),
                    'profit_margin' => $usedMobileSales > 0 && $usedMobileProfit > 0 ? round(($usedMobileProfit / $usedMobileSales) * 100, 1) : 0,
                    'in_stock_count' => $usedMobileInStockCount,
                    'in_stock_investment' => round($usedMobileInStockInvestment, 2),
                ],
                'attention' => $attention,
                'payment_reminders' => $this->getPaymentDueReminders($shopId),
                'recent_activity' => $recentActivities,
            ],
        ]);
    }

    /**
     * Operational summary for Staff dashboard (scoped strictly to granted permissions, no owner profit data).
     */
    public function staffDashboard(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        $period = $request->input('period', 'today');
        $now = Carbon::now();
        if ($period === 'this_month') {
            $startDate = $now->copy()->startOfMonth();
            $endDate = $now->copy()->endOfMonth();
        } else {
            $startDate = $now->copy()->startOfDay();
            $endDate = $now->copy()->endOfDay();
        }

        $data = [
            'period' => $period,
            'permissions' => $user->permissions ?? [],
        ];

        if ($user->role === 'owner' || $user->hasPermission('repairs')) {
            $repairsBase = Repair::forShop($shopId)->whereBetween('created_at', [$startDate, $endDate]);
            $data['repairs'] = [
                'total' => (int) (clone $repairsBase)->count(),
                'pending' => (int) Repair::forShop($shopId)->whereIn('repair_status', ['received', 'diagnosing', 'waiting_customer', 'waiting_parts', 'pending_approval'])->count(),
                'in_progress' => (int) Repair::forShop($shopId)->whereIn('repair_status', ['repairing', 'in_progress'])->count(),
                'ready' => (int) Repair::forShop($shopId)->where('repair_status', 'ready')->count(),
                'delivered' => (int) (clone $repairsBase)->where('repair_status', 'delivered')->count(),
            ];
        }

        if ($user->role === 'owner' || $user->hasPermission('sales')) {
            $salesBase = Sale::forShop($shopId)->whereBetween('sale_date', [$startDate->toDateString(), $endDate->toDateString()]);
            $data['sales'] = [
                'count' => (int) (clone $salesBase)->count(),
                'total_amount' => round((float) (clone $salesBase)->sum('grand_total'), 2),
            ];
        }

        if ($user->role === 'owner' || $user->hasPermission('used_mobiles')) {
            $data['used_mobiles'] = [
                'in_stock_count' => (int) UsedMobile::forShop($shopId)->where('status', 'in_stock')->count(),
                'sold_count' => (int) UsedMobile::forShop($shopId)->where('status', 'sold')->whereBetween('sale_date', [$startDate->toDateString(), $endDate->toDateString()])->count(),
            ];
        }

        if ($user->role === 'owner' || $user->hasPermission('purchases')) {
            $purchasesBase = Purchase::forShop($shopId)->whereBetween('purchase_date', [$startDate->toDateString(), $endDate->toDateString()]);
            $data['purchases'] = [
                'count' => (int) (clone $purchasesBase)->count(),
                'total_amount' => round((float) (clone $purchasesBase)->sum('grand_total'), 2),
            ];
        }

        if ($user->role === 'owner' || $user->hasPermission('expenses')) {
            $expensesBase = Expense::forShop($shopId)->whereBetween('expense_date', [$startDate->toDateString(), $endDate->toDateString()]);
            $data['expenses'] = [
                'count' => (int) (clone $expensesBase)->count(),
                'total_amount' => round((float) (clone $expensesBase)->sum('amount'), 2),
            ];
        }

        if ($user->role === 'owner' || $user->hasPermission('customers')) {
            $data['customers'] = [
                'total' => (int) DB::table('customers')->where('shop_id', $shopId)->whereNull('deleted_at')->count(),
            ];
        }

        $data['payment_reminders'] = $this->getPaymentDueReminders(
            $shopId,
            $user->role === 'owner' || $user->hasPermission('sales'),
            $user->role === 'owner' || $user->hasPermission('repairs')
        );

        return response()->json([
            'success' => true,
            'data' => $data,
        ]);
    }

    /**
     * Get overdue, due today, and due tomorrow (1-day prior) remaining payment reminders
     * across Sales and Repairs.
     */
    private function getPaymentDueReminders(int $shopId, bool $includeSales = true, bool $includeRepairs = true): array
    {
        $today = Carbon::today();
        $tomorrow = Carbon::tomorrow();
        $reminders = [];

        if ($includeSales) {
            $sales = Sale::forShop($shopId)
                ->where('amount_due', '>', 0)
                ->whereNotNull('payment_due_date')
                ->whereDate('payment_due_date', '<=', $tomorrow->toDateString())
                ->with('customer:id,name,mobile')
                ->get();

            foreach ($sales as $sale) {
                $dueDate = Carbon::parse($sale->payment_due_date)->startOfDay();
                $daysDiff = (int) $today->diffInDays($dueDate, false);
                $urgency = $daysDiff < 0 ? 'overdue' : ($daysDiff === 0 ? 'today' : 'tomorrow');
                $reminders[] = [
                    'type' => 'sale',
                    'id' => $sale->id,
                    'reference_number' => $sale->invoice_number,
                    'customer_name' => $sale->customer?->name ?? $sale->customer_name ?? 'Customer',
                    'customer_phone' => $sale->customer?->mobile ?? $sale->customer_mobile,
                    'device_name' => null,
                    'total_amount' => round((float) $sale->grand_total, 2),
                    'amount_paid' => round((float) $sale->amount_paid, 2),
                    'amount_due' => round((float) $sale->amount_due, 2),
                    'payment_due_date' => $dueDate->toDateString(),
                    'urgency' => $urgency,
                    'days_diff' => $daysDiff,
                ];
            }
        }

        if ($includeRepairs) {
            $repairs = Repair::forShop($shopId)
                ->where('amount_due', '>', 0)
                ->whereNotNull('payment_due_date')
                ->where('repair_status', '!=', 'cancelled')
                ->whereDate('payment_due_date', '<=', $tomorrow->toDateString())
                ->with(['customer:id,name,mobile', 'device:id,brand,model'])
                ->get();

            foreach ($repairs as $repair) {
                $dueDate = Carbon::parse($repair->payment_due_date)->startOfDay();
                $daysDiff = (int) $today->diffInDays($dueDate, false);
                $urgency = $daysDiff < 0 ? 'overdue' : ($daysDiff === 0 ? 'today' : 'tomorrow');
                $deviceName = $repair->device ? trim(($repair->device->brand ?? '') . ' ' . ($repair->device->model ?? '')) : null;
                $reminders[] = [
                    'type' => 'repair',
                    'id' => $repair->id,
                    'reference_number' => $repair->job_number,
                    'customer_name' => $repair->customer?->name ?? 'Customer',
                    'customer_phone' => $repair->customer?->mobile,
                    'device_name' => $deviceName ?: null,
                    'total_amount' => round((float) $repair->effective_cost, 2),
                    'amount_paid' => round((float) $repair->amount_paid, 2),
                    'amount_due' => round((float) $repair->amount_due, 2),
                    'payment_due_date' => $dueDate->toDateString(),
                    'urgency' => $urgency,
                    'days_diff' => $daysDiff,
                ];
            }
        }

        usort($reminders, function ($a, $b) {
            $cmp = strcmp($a['payment_due_date'], $b['payment_due_date']);
            return $cmp !== 0 ? $cmp : ($b['amount_due'] <=> $a['amount_due']);
        });

        return $reminders;
    }
}