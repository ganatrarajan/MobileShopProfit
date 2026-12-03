<?php

namespace App\Http\Controllers\Api\V1\Admin;

use App\Http\Controllers\Controller;
use App\Models\PaymentTransaction;
use App\Models\Plan;
use App\Models\Subscription;
use App\Traits\ApiResponse;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AdminRevenueController extends Controller
{
    use ApiResponse;

    public function index(Request $request): JsonResponse
    {
        $now = now();
        $period = $request->input('period', 'all');
        $dateFrom = $request->input('date_from');
        $dateTo = $request->input('date_to');

        // Resolve preset period into date_from / date_to when custom dates aren't explicitly provided
        if (!$dateFrom && !$dateTo && $period !== 'all') {
            match ($period) {
                '7d'         => [$dateFrom, $dateTo] = [$now->copy()->subDays(6)->toDateString(), $now->toDateString()],
                '30d'        => [$dateFrom, $dateTo] = [$now->copy()->subDays(29)->toDateString(), $now->toDateString()],
                '90d'        => [$dateFrom, $dateTo] = [$now->copy()->subDays(89)->toDateString(), $now->toDateString()],
                'this_month' => [$dateFrom, $dateTo] = [$now->copy()->startOfMonth()->toDateString(), $now->toDateString()],
                'last_month' => [$dateFrom, $dateTo] = [$now->copy()->subMonth()->startOfMonth()->toDateString(), $now->copy()->subMonth()->endOfMonth()->toDateString()],
                'this_year'  => [$dateFrom, $dateTo] = [$now->copy()->startOfYear()->toDateString(), $now->toDateString()],
                default      => null,
            };
        }

        // Base query with non-status filters (used for status breakdown & success rate)
        $baseQuery = PaymentTransaction::query();

        if ($request->filled('shop_id')) {
            $baseQuery->where('payment_transactions.shop_id', $request->shop_id);
        }

        if ($request->filled('plan_id')) {
            $baseQuery->where('payment_transactions.plan_id', $request->plan_id);
        }

        if ($request->filled('payment_method')) {
            $baseQuery->where('payment_transactions.payment_method', $request->payment_method);
        }

        if ($dateFrom) {
            $baseQuery->whereDate('payment_transactions.created_at', '>=', $dateFrom);
        }

        if ($dateTo) {
            $baseQuery->whereDate('payment_transactions.created_at', '<=', $dateTo);
        }

        if ($request->filled('search')) {
            $s = $request->search;
            $baseQuery->where(function ($q) use ($s) {
                $q->where('payment_transactions.order_id', 'like', "%{$s}%")
                    ->orWhere('payment_transactions.payment_id', 'like', "%{$s}%")
                    ->orWhereHas('shop', fn ($sq) => $sq->where('name', 'like', "%{$s}%"))
                    ->orWhereHas('user', fn ($uq) => $uq->where('name', 'like', "%{$s}%")->orWhere('email', 'like', "%{$s}%"));
            });
        }

        // KPI metrics
        $successfulQuery = (clone $baseQuery)->where('payment_transactions.status', 'successful');
        $totalRevenue = (float) (clone $successfulQuery)->sum('payment_transactions.amount');
        $successfulCount = (clone $successfulQuery)->count();
        $failedPaymentsCount = (clone $baseQuery)->where('payment_transactions.status', 'failed')->count();
        $pendingPaymentsCount = (clone $baseQuery)->where('payment_transactions.status', 'pending')->count();
        $avgTransactionValue = $successfulCount > 0 ? round($totalRevenue / $successfulCount, 2) : 0;

        $totalAttempted = $successfulCount + $failedPaymentsCount;
        $successRate = $totalAttempted > 0 ? round(($successfulCount / $totalAttempted) * 100, 1) : 0;

        $revenueThisMonth = (float) PaymentTransaction::where('status', 'successful')
            ->when($request->filled('shop_id'), fn ($q) => $q->where('shop_id', $request->shop_id))
            ->when($request->filled('plan_id'), fn ($q) => $q->where('plan_id', $request->plan_id))
            ->where('created_at', '>=', $now->copy()->startOfMonth())
            ->sum('amount');

        $revenueToday = (float) PaymentTransaction::where('status', 'successful')
            ->when($request->filled('shop_id'), fn ($q) => $q->where('shop_id', $request->shop_id))
            ->when($request->filled('plan_id'), fn ($q) => $q->where('plan_id', $request->plan_id))
            ->whereDate('created_at', $now->toDateString())
            ->sum('amount');

        $paidSubscriptionsCount = Subscription::where('payment_status', 'paid')
            ->when($request->filled('shop_id'), fn ($q) => $q->where('shop_id', $request->shop_id))
            ->when($request->filled('plan_id'), fn ($q) => $q->where('plan_id', $request->plan_id))
            ->count();

        // Trend chart: daily for <= 60 days (or default last 30 days when 'all'), monthly for > 60 days
        $trendStart = $dateFrom ? Carbon::parse($dateFrom)->startOfDay() : $now->copy()->subDays(29)->startOfDay();
        $trendEnd = $dateTo ? Carbon::parse($dateTo)->endOfDay() : $now->copy()->endOfDay();
        $spanDays = $trendStart->diffInDays($trendEnd) + 1;
        $trendGranularity = $spanDays > 60 ? 'monthly' : 'daily';

        if ($trendGranularity === 'monthly') {
            $trendRows = (clone $baseQuery)
                ->selectRaw("DATE_FORMAT(created_at, '%Y-%m') as bucket")
                ->selectRaw("SUM(CASE WHEN status = 'successful' THEN amount ELSE 0 END) as revenue")
                ->selectRaw("SUM(CASE WHEN status = 'successful' THEN 1 ELSE 0 END) as success_count")
                ->selectRaw("SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END) as failed_count")
                ->whereBetween('created_at', [$trendStart, $trendEnd])
                ->groupBy('bucket')
                ->orderBy('bucket')
                ->get()
                ->keyBy('bucket');

            $revenueTrend = [];
            $cursor = $trendStart->copy()->startOfMonth();
            while ($cursor->lte($trendEnd)) {
                $key = $cursor->format('Y-m');
                $row = $trendRows->get($key);
                $revenueTrend[] = [
                    'label'         => $cursor->format('M Y'),
                    'revenue'       => $row ? (float) $row->revenue : 0,
                    'success_count' => $row ? (int) $row->success_count : 0,
                    'failed_count'  => $row ? (int) $row->failed_count : 0,
                ];
                $cursor->addMonth();
            }
        } else {
            $trendRows = (clone $baseQuery)
                ->selectRaw("DATE(created_at) as bucket")
                ->selectRaw("SUM(CASE WHEN status = 'successful' THEN amount ELSE 0 END) as revenue")
                ->selectRaw("SUM(CASE WHEN status = 'successful' THEN 1 ELSE 0 END) as success_count")
                ->selectRaw("SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END) as failed_count")
                ->whereBetween('created_at', [$trendStart, $trendEnd])
                ->groupBy('bucket')
                ->orderBy('bucket')
                ->get()
                ->keyBy('bucket');

            $revenueTrend = [];
            $cursor = $trendStart->copy();
            while ($cursor->lte($trendEnd)) {
                $key = $cursor->toDateString();
                $row = $trendRows->get($key);
                $revenueTrend[] = [
                    'label'         => $cursor->format('d M'),
                    'revenue'       => $row ? (float) $row->revenue : 0,
                    'success_count' => $row ? (int) $row->success_count : 0,
                    'failed_count'  => $row ? (int) $row->failed_count : 0,
                ];
                $cursor->addDay();
            }
        }

        // Monthly revenue comparison (last 12 months)
        $twelveMonthsAgo = $now->copy()->subMonths(11)->startOfMonth();
        $monthlyRows = PaymentTransaction::where('status', 'successful')
            ->when($request->filled('shop_id'), fn ($q) => $q->where('shop_id', $request->shop_id))
            ->when($request->filled('plan_id'), fn ($q) => $q->where('plan_id', $request->plan_id))
            ->when($request->filled('payment_method'), fn ($q) => $q->where('payment_method', $request->payment_method))
            ->where('created_at', '>=', $twelveMonthsAgo)
            ->selectRaw("DATE_FORMAT(created_at, '%Y-%m') as bucket, SUM(amount) as revenue, COUNT(*) as tx_count")
            ->groupBy('bucket')
            ->orderBy('bucket')
            ->get()
            ->keyBy('bucket');

        $monthlyComparison = [];
        for ($i = 11; $i >= 0; $i--) {
            $m = $now->copy()->subMonths($i);
            $key = $m->format('Y-m');
            $row = $monthlyRows->get($key);
            $monthlyComparison[] = [
                'label'    => $m->format('M Y'),
                'revenue'  => $row ? (float) $row->revenue : 0,
                'tx_count' => $row ? (int) $row->tx_count : 0,
            ];
        }

        // Breakdown by Plan
        $byPlan = (clone $successfulQuery)
            ->leftJoin('plans', 'payment_transactions.plan_id', '=', 'plans.id')
            ->selectRaw("COALESCE(plans.name, 'Other / Add-on') as plan_name, SUM(payment_transactions.amount) as revenue, COUNT(*) as tx_count")
            ->groupBy('plan_name')
            ->orderByDesc('revenue')
            ->get()
            ->map(fn ($r) => [
                'label'    => $r->plan_name,
                'revenue'  => (float) $r->revenue,
                'tx_count' => (int) $r->tx_count,
            ]);

        // Breakdown by Payment Method
        $byMethod = (clone $successfulQuery)
            ->selectRaw("COALESCE(NULLIF(payment_method, ''), gateway_name, 'Online') as method_name, SUM(amount) as revenue, COUNT(*) as tx_count")
            ->groupBy('method_name')
            ->orderByDesc('revenue')
            ->get()
            ->map(fn ($r) => [
                'label'    => strtoupper($r->method_name),
                'revenue'  => (float) $r->revenue,
                'tx_count' => (int) $r->tx_count,
            ]);

        // Top 10 Shops by Revenue
        $topShops = (clone $successfulQuery)
            ->leftJoin('shops', 'payment_transactions.shop_id', '=', 'shops.id')
            ->selectRaw("payment_transactions.shop_id, COALESCE(shops.name, CONCAT('Shop #', payment_transactions.shop_id)) as shop_name, SUM(payment_transactions.amount) as revenue, COUNT(*) as tx_count, MAX(payment_transactions.created_at) as last_paid_at")
            ->groupBy('payment_transactions.shop_id', 'shops.name')
            ->orderByDesc('revenue')
            ->limit(10)
            ->get()
            ->map(fn ($r) => [
                'shop_id'      => (int) $r->shop_id,
                'shop_name'    => $r->shop_name,
                'revenue'      => (float) $r->revenue,
                'tx_count'     => (int) $r->tx_count,
                'last_paid_at' => $r->last_paid_at,
            ]);

        // Filterable & Sortable Transactions Table
        $txQuery = (clone $baseQuery)->with(['shop', 'user', 'plan']);
        $statusFilter = $request->input('status', 'successful');
        if ($statusFilter && $statusFilter !== 'all') {
            $txQuery->where('status', $statusFilter);
        }

        $sort = $request->input('sort', 'newest');
        match ($sort) {
            'oldest'      => $txQuery->orderBy('created_at', 'asc')->orderBy('id', 'asc'),
            'amount_desc' => $txQuery->orderBy('amount', 'desc')->orderBy('created_at', 'desc'),
            'amount_asc'  => $txQuery->orderBy('amount', 'asc')->orderBy('created_at', 'desc'),
            default       => $txQuery->orderBy('created_at', 'desc')->orderBy('id', 'desc'),
        };

        $perPage = (int) $request->input('per_page', 15);
        $recentPayments = $txQuery->paginate($perPage);

        // Filter dropdown options
        $plans = Plan::select('id', 'name', 'price')->orderBy('sort_order')->get();
        $methods = PaymentTransaction::whereNotNull('payment_method')
            ->where('payment_method', '!=', '')
            ->distinct()
            ->pluck('payment_method')
            ->values();

        return $this->successResponse([
            'total_revenue'            => $totalRevenue,
            'revenue_this_month'       => $revenueThisMonth,
            'revenue_today'            => $revenueToday,
            'avg_transaction_value'    => $avgTransactionValue,
            'paid_subscriptions_count' => $paidSubscriptionsCount,
            'successful_count'         => $successfulCount,
            'failed_payments_count'    => $failedPaymentsCount,
            'pending_payments_count'   => $pendingPaymentsCount,
            'success_rate'             => $successRate,
            'trend_granularity'        => $trendGranularity,
            'revenue_trend'            => $revenueTrend,
            'monthly_comparison'       => $monthlyComparison,
            'by_plan'                  => $byPlan,
            'by_method'                => $byMethod,
            'by_status'                => [
                'successful' => $successfulCount,
                'failed'     => $failedPaymentsCount,
                'pending'    => $pendingPaymentsCount,
            ],
            'top_shops'                => $topShops,
            'plans'                    => $plans,
            'methods'                  => $methods,
            'recent_payments'          => $recentPayments,
            'applied_filters'          => [
                'period'    => $period,
                'date_from' => $dateFrom,
                'date_to'   => $dateTo,
            ],
        ], 'Revenue summary retrieved');
    }
}
