<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CashRegisterSession;
use App\Models\CashTransaction;
use App\Models\Expense;
use App\Models\PurchasePayment;
use App\Models\RepairPayment;
use App\Models\SalePayment;
use App\Models\TechnicianPayment;
use App\Models\UsedMobile;
use App\Models\UsedMobilePayment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Hash;

class CashRegisterController extends Controller
{
    private function checkPermission($user): ?JsonResponse
    {
        if ($user->role !== 'owner' && !$user->hasPermission('cash_register')) {
            return response()->json([
                'success' => false,
                'message' => 'You do not have permission to access Cash & Money Management.',
            ], 403);
        }
        return null;
    }

    private function isCashMethod(?string $method): bool
    {
        $m = strtolower(trim((string) $method));
        return $m === '' || $m === 'cash';
    }

    private function buildDayData(int $shopId, string $date): array
    {
        $session = CashRegisterSession::forShop($shopId)
            ->whereDate('register_date', $date)
            ->first();

        $lastClosed = CashRegisterSession::forShop($shopId)
            ->where('status', 'closed')
            ->whereDate('register_date', '<', $date)
            ->orderByDesc('register_date')
            ->first();

        $suggestedOpeningCash = $lastClosed ? (float) $lastClosed->actual_closing_cash : 0.0;
        $openingCash = $session ? (float) $session->opening_cash : $suggestedOpeningCash;
        $openingOnline = $session ? (float) $session->opening_online : 0.0;

        $cashIn = 0.0;
        $cashOut = 0.0;
        $onlineIn = 0.0;
        $onlineOut = 0.0;
        $timeline = [];

        $pushEntry = function (array $entry) use (&$cashIn, &$cashOut, &$onlineIn, &$onlineOut, &$timeline) {
            $amt = (float) $entry['amount'];
            if ($entry['mode'] === 'cash') {
                if ($entry['direction'] === 'in') {
                    $cashIn += $amt;
                } else {
                    $cashOut += $amt;
                }
            } else {
                if ($entry['direction'] === 'in') {
                    $onlineIn += $amt;
                } else {
                    $onlineOut += $amt;
                }
            }
            $timeline[] = $entry;
        };

        // 1. Repair Payments (IN)
        $repairPayments = RepairPayment::where('shop_id', $shopId)
            ->whereDate('payment_date', $date)
            ->with(['repair.customer'])
            ->get();
        foreach ($repairPayments as $rp) {
            $isCash = $this->isCashMethod($rp->payment_method);
            $custName = $rp->repair?->customer?->name;
            $pushEntry([
                'id'           => 'repair_' . $rp->id,
                'entity_id'    => (int) $rp->repair_id,
                'is_manual'    => false,
                'source'       => 'Repair',
                'title'        => 'Repair #' . ($rp->repair?->job_number ?? $rp->repair_id),
                'subtitle'     => $custName ? "Customer: {$custName}" : null,
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($rp->payment_method ?: 'CASH'),
                'direction'    => 'in',
                'amount'       => round((float) $rp->amount, 2),
                'notes'        => $rp->notes,
                'timestamp'    => $rp->created_at?->toIso8601String(),
            ]);
        }

        // 2. Sale Payments (IN)
        $salePayments = SalePayment::where('shop_id', $shopId)
            ->whereDate('payment_date', $date)
            ->with(['sale.customer'])
            ->get();
        foreach ($salePayments as $sp) {
            $isCash = $this->isCashMethod($sp->payment_method);
            $custName = $sp->sale?->customer?->name;
            $pushEntry([
                'id'           => 'sale_' . $sp->id,
                'entity_id'    => (int) $sp->sale_id,
                'is_manual'    => false,
                'source'       => 'Sale',
                'title'        => 'Invoice #' . ($sp->sale?->invoice_number ?? $sp->sale_id),
                'subtitle'     => $custName ? "Customer: {$custName}" : null,
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($sp->payment_method ?: 'CASH'),
                'direction'    => 'in',
                'amount'       => round((float) $sp->amount, 2),
                'notes'        => $sp->notes,
                'timestamp'    => $sp->created_at?->toIso8601String(),
            ]);
        }

        // 3. Used Mobile Sale Payments (IN)
        $usedSalePayments = UsedMobilePayment::where('shop_id', $shopId)
            ->whereDate('payment_date', $date)
            ->whereHas('usedMobile')
            ->with('usedMobile')
            ->get();
        foreach ($usedSalePayments as $up) {
            $isCash = $this->isCashMethod($up->payment_method);
            $buyer = $up->usedMobile?->buyer_name;
            $pushEntry([
                'id'           => 'used_sale_' . $up->id,
                'entity_id'    => (int) $up->used_mobile_id,
                'is_manual'    => false,
                'source'       => 'Used Mobile',
                'title'        => 'Sold: ' . trim(($up->usedMobile?->brand ?? '') . ' ' . ($up->usedMobile?->model ?? '')),
                'subtitle'     => $buyer ? "Buyer: {$buyer}" : null,
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($up->payment_method ?: 'CASH'),
                'direction'    => 'in',
                'amount'       => round((float) $up->amount, 2),
                'notes'        => $up->notes,
                'timestamp'    => $up->created_at?->toIso8601String(),
            ]);
        }

        // 4. Used Mobile Purchases (OUT)
        $usedPurchases = UsedMobile::forShop($shopId)
            ->whereDate('purchase_date', $date)
            ->get();
        foreach ($usedPurchases as $um) {
            if ((float) $um->purchase_price <= 0) {
                continue;
            }
            $isCash = $this->isCashMethod($um->payment_mode);
            $pushEntry([
                'id'           => 'used_buy_' . $um->id,
                'entity_id'    => (int) $um->id,
                'is_manual'    => false,
                'source'       => 'Used Purchase',
                'title'        => 'Bought: ' . trim($um->brand . ' ' . $um->model),
                'subtitle'     => $um->seller_name ? "Seller: {$um->seller_name}" : null,
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($um->payment_mode ?: 'CASH'),
                'direction'    => 'out',
                'amount'       => round((float) $um->purchase_price, 2),
                'notes'        => $um->purchase_ref_number,
                'timestamp'    => $um->created_at?->toIso8601String(),
            ]);
        }

        // 5. Expenses (OUT)
        $expenses = Expense::forShop($shopId)
            ->whereDate('expense_date', $date)
            ->with('category')
            ->get();
        foreach ($expenses as $exp) {
            $isCash = $this->isCashMethod($exp->payment_method);
            $pushEntry([
                'id'           => 'expense_' . $exp->id,
                'entity_id'    => (int) $exp->id,
                'is_manual'    => false,
                'source'       => 'Expense',
                'title'        => $exp->title,
                'subtitle'     => $exp->category?->name ? "Category: {$exp->category->name}" : null,
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($exp->payment_method ?: 'CASH'),
                'direction'    => 'out',
                'amount'       => round((float) $exp->amount, 2),
                'notes'        => $exp->notes,
                'timestamp'    => $exp->created_at?->toIso8601String(),
            ]);
        }

        // 6. Vendor / Purchase Payments (OUT)
        $purchasePayments = PurchasePayment::where('shop_id', $shopId)
            ->whereDate('payment_date', $date)
            ->with('vendor')
            ->get();
        foreach ($purchasePayments as $pp) {
            $isCash = $this->isCashMethod($pp->payment_method);
            $pushEntry([
                'id'           => 'vendor_' . $pp->id,
                'entity_id'    => $pp->vendor_id ? (int) $pp->vendor_id : null,
                'is_manual'    => false,
                'source'       => 'Vendor',
                'title'        => 'Paid: ' . ($pp->vendor?->name ?? 'Supplier'),
                'subtitle'     => $pp->purchase_id ? "Purchase #{$pp->purchase_id}" : 'Vendor Payment',
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($pp->payment_method ?: 'CASH'),
                'direction'    => 'out',
                'amount'       => round((float) $pp->amount, 2),
                'notes'        => $pp->notes,
                'timestamp'    => $pp->created_at?->toIso8601String(),
            ]);
        }

        // 7. Technician Payments (OUT)
        $techPayments = TechnicianPayment::where('shop_id', $shopId)
            ->whereDate('payment_date', $date)
            ->with('technician')
            ->get();
        foreach ($techPayments as $tp) {
            $isCash = $this->isCashMethod($tp->payment_method);
            $pushEntry([
                'id'           => 'tech_' . $tp->id,
                'entity_id'    => $tp->technician_id ? (int) $tp->technician_id : null,
                'is_manual'    => false,
                'source'       => 'Technician',
                'title'        => 'Tech: ' . ($tp->technician?->name ?? 'Technician'),
                'subtitle'     => $tp->repair_id ? "Repair #{$tp->repair_id}" : 'Technician Payout',
                'mode'         => $isCash ? 'cash' : 'online',
                'method_label' => strtoupper($tp->payment_method ?: 'CASH'),
                'direction'    => 'out',
                'amount'       => round((float) $tp->amount, 2),
                'notes'        => $tp->notes,
                'timestamp'    => $tp->created_at?->toIso8601String(),
            ]);
        }

        // 8. Manual Cash Register Transactions
        $manualTxs = CashTransaction::forShop($shopId)
            ->whereDate('transaction_date', $date)
            ->get();
        foreach ($manualTxs as $mt) {
            if ($mt->type === 'bank_deposit') {
                // Cash leaves drawer -> enters Online/Bank
                $pushEntry([
                    'id'             => 'manual_' . $mt->id,
                    'transaction_id' => $mt->id,
                    'is_manual'      => true,
                    'source'         => 'Manual',
                    'title'          => $mt->category ?: 'Bank Deposit (Cash → Bank)',
                    'mode'           => 'cash',
                    'method_label'   => 'BANK DEPOSIT',
                    'direction'      => 'out',
                    'amount'         => round((float) $mt->amount, 2),
                    'notes'          => $mt->notes,
                    'timestamp'      => $mt->created_at?->toIso8601String(),
                ]);
                $onlineIn += (float) $mt->amount;
            } elseif ($mt->type === 'cash_withdraw') {
                // Cash withdrawn from Bank -> enters Cash drawer
                $pushEntry([
                    'id'             => 'manual_' . $mt->id,
                    'transaction_id' => $mt->id,
                    'is_manual'      => true,
                    'source'         => 'Manual',
                    'title'          => $mt->category ?: 'Bank Withdrawal (Bank → Cash)',
                    'mode'           => 'cash',
                    'method_label'   => 'ATM / BANK',
                    'direction'      => 'in',
                    'amount'         => round((float) $mt->amount, 2),
                    'notes'          => $mt->notes,
                    'timestamp'      => $mt->created_at?->toIso8601String(),
                ]);
                $onlineOut += (float) $mt->amount;
            } else {
                $pushEntry([
                    'id'             => 'manual_' . $mt->id,
                    'transaction_id' => $mt->id,
                    'is_manual'      => true,
                    'source'         => 'Manual',
                    'title'          => $mt->category ?: ($mt->direction === 'in' ? 'Cash Added' : 'Cash Out'),
                    'mode'           => $mt->mode,
                    'method_label'   => strtoupper($mt->mode),
                    'direction'      => $mt->direction,
                    'amount'         => round((float) $mt->amount, 2),
                    'notes'          => $mt->notes,
                    'timestamp'      => $mt->created_at?->toIso8601String(),
                ]);
            }
        }

        usort($timeline, fn ($a, $b) => strcmp((string) ($b['timestamp'] ?? ''), (string) ($a['timestamp'] ?? '')));

        $expectedCash = round($openingCash + $cashIn - $cashOut, 2);
        $netOnline = round($openingOnline + $onlineIn - $onlineOut, 2);

        return [
            'date'                    => $date,
            'session'                 => $session,
            'is_opened'               => $session !== null,
            'is_closed'               => $session?->status === 'closed',
            'suggested_opening_cash'  => round($suggestedOpeningCash, 2),
            'opening_cash'            => round($openingCash, 2),
            'opening_online'          => round($openingOnline, 2),
            'cash_in'                 => round($cashIn, 2),
            'cash_out'                => round($cashOut, 2),
            'expected_cash'           => $expectedCash,
            'online_in'               => round($onlineIn, 2),
            'online_out'              => round($onlineOut, 2),
            'net_online'              => $netOnline,
            'total_in'                => round($cashIn + $onlineIn, 2),
            'total_out'               => round($cashOut + $onlineOut, 2),
            'net_total_balance'       => round($expectedCash + $netOnline, 2),
            'timeline'                => $timeline,
        ];
    }

    public function summary(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $date = $request->input('date', Carbon::now()->toDateString());
        $data = $this->buildDayData((int) $shopId, $date);

        $modeFilter = $request->input('mode', 'all');
        $dirFilter = $request->input('direction', 'all');
        if ($modeFilter !== 'all' || $dirFilter !== 'all') {
            $data['timeline'] = array_values(array_filter($data['timeline'], function ($item) use ($modeFilter, $dirFilter) {
                if ($modeFilter !== 'all' && $item['mode'] !== $modeFilter) {
                    return false;
                }
                if ($dirFilter !== 'all' && $item['direction'] !== $dirFilter) {
                    return false;
                }
                return true;
            }));
        }

        return response()->json([
            'success' => true,
            'message' => 'Cash register summary retrieved.',
            'data'    => $data,
        ]);
    }

    public function openDay(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validate([
            'register_date'  => ['nullable', 'date'],
            'opening_cash'   => ['required', 'numeric', 'min:0'],
            'opening_online' => ['nullable', 'numeric', 'min:0'],
        ]);

        $date = $validated['register_date'] ?? Carbon::now()->toDateString();
        $existing = CashRegisterSession::forShop($shopId)->whereDate('register_date', $date)->first();

        if ($existing && $existing->status === 'closed') {
            return response()->json([
                'success' => false,
                'message' => 'This day register is already closed.',
            ], 422);
        }

        $session = CashRegisterSession::updateOrCreate(
            ['shop_id' => $shopId, 'register_date' => $date],
            [
                'status'         => 'open',
                'opening_cash'   => round((float) $validated['opening_cash'], 2),
                'opening_online' => round((float) ($validated['opening_online'] ?? 0), 2),
                'opened_by'      => $existing?->opened_by ?? $user->id,
                'opened_at'      => $existing?->opened_at ?? now(),
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'Day register opened.',
            'data'    => $this->buildDayData((int) $shopId, $date),
        ]);
    }

    public function addTransaction(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validate([
            'transaction_date' => ['nullable', 'date'],
            'type'             => ['required', 'in:cash_in,cash_out,online_in,online_out,bank_deposit,cash_withdraw'],
            'amount'           => ['required', 'numeric', 'gt:0'],
            'category'         => ['nullable', 'string', 'max:100'],
            'notes'            => ['nullable', 'string', 'max:500'],
        ]);

        $date = $validated['transaction_date'] ?? Carbon::now()->toDateString();
        $session = CashRegisterSession::forShop($shopId)->whereDate('register_date', $date)->first();

        if ($session && $session->status === 'closed') {
            return response()->json([
                'success' => false,
                'message' => 'Cannot add entries to a closed register.',
            ], 422);
        }

        if (!$session) {
            $lastClosed = CashRegisterSession::forShop($shopId)
                ->where('status', 'closed')
                ->whereDate('register_date', '<', $date)
                ->orderByDesc('register_date')
                ->first();
            $session = CashRegisterSession::create([
                'shop_id'       => $shopId,
                'register_date' => $date,
                'status'        => 'open',
                'opening_cash'  => $lastClosed ? (float) $lastClosed->actual_closing_cash : 0,
                'opened_by'     => $user->id,
                'opened_at'     => now(),
            ]);
        }

        $type = $validated['type'];
        $mode = in_array($type, ['online_in', 'online_out'], true) ? 'online' : 'cash';
        $direction = in_array($type, ['cash_in', 'online_in', 'cash_withdraw'], true) ? 'in' : 'out';

        CashTransaction::create([
            'shop_id'          => $shopId,
            'session_id'       => $session->id,
            'transaction_date' => $date,
            'type'             => $type,
            'mode'             => $mode,
            'direction'        => $direction,
            'amount'           => round((float) $validated['amount'], 2),
            'category'         => $validated['category'] ?? null,
            'notes'            => $validated['notes'] ?? null,
            'created_by'       => $user->id,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Entry recorded.',
            'data'    => $this->buildDayData((int) $shopId, $date),
        ], 201);
    }

    public function deleteTransaction(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;

        $tx = CashTransaction::forShop($shopId)->find($id);
        if (!$tx) {
            return response()->json(['success' => false, 'message' => 'Entry not found.'], 404);
        }

        if ($tx->session && $tx->session->status === 'closed') {
            return response()->json(['success' => false, 'message' => 'Cannot delete entry from a closed day.'], 422);
        }

        $date = $tx->transaction_date->format('Y-m-d');
        $tx->delete();

        return response()->json([
            'success' => true,
            'message' => 'Entry deleted.',
            'data'    => $this->buildDayData((int) $shopId, $date),
        ]);
    }

    public function closeDay(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validate([
            'register_date'       => ['nullable', 'date'],
            'actual_closing_cash' => ['required', 'numeric', 'min:0'],
            'denominations'       => ['nullable', 'array'],
            'closing_notes'       => ['nullable', 'string', 'max:1000'],
        ]);

        $date = $validated['register_date'] ?? Carbon::now()->toDateString();
        $dayData = $this->buildDayData((int) $shopId, $date);
        $expected = (float) $dayData['expected_cash'];
        $actual = round((float) $validated['actual_closing_cash'], 2);
        $diff = round($actual - $expected, 2);

        $session = CashRegisterSession::updateOrCreate(
            ['shop_id' => $shopId, 'register_date' => $date],
            [
                'status'                => 'closed',
                'opening_cash'          => $dayData['opening_cash'],
                'opening_online'        => $dayData['opening_online'],
                'expected_closing_cash' => $expected,
                'actual_closing_cash'   => $actual,
                'cash_difference'       => $diff,
                'denominations'         => $validated['denominations'] ?? null,
                'closing_notes'         => $validated['closing_notes'] ?? null,
                'opened_by'             => $dayData['session']?->opened_by ?? $user->id,
                'opened_at'             => $dayData['session']?->opened_at ?? now(),
                'closed_by'             => $user->id,
                'closed_at'             => now(),
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'Day register closed successfully.',
            'data'    => $this->buildDayData((int) $shopId, $date),
        ]);
    }

    public function reopenDay(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        if ($user->role !== 'owner') {
            return response()->json([
                'success' => false,
                'message' => 'Only shop admin can re-open a closed day register.',
            ], 403);
        }

        if (empty($user->security_pin)) {
            return response()->json([
                'success'            => false,
                'message'            => 'No security PIN has been set yet. Please set up your 4-digit Security PIN first.',
                'requires_pin_setup' => true,
            ], 422);
        }

        $validated = $request->validate([
            'register_date' => ['nullable', 'date'],
            'security_pin'  => ['required', 'string'],
        ]);

        if (!Hash::check($validated['security_pin'], $user->security_pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Invalid Security PIN. Please try again.',
            ], 422);
        }

        $date = $validated['register_date'] ?? Carbon::now()->toDateString();
        $session = CashRegisterSession::forShop($shopId)->whereDate('register_date', $date)->first();

        if (!$session || $session->status !== 'closed') {
            return response()->json([
                'success' => false,
                'message' => 'This day register is not closed.',
            ], 422);
        }

        $session->update([
            'status'    => 'open',
            'closed_by' => null,
            'closed_at' => null,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Day register re-opened successfully.',
            'data'    => $this->buildDayData((int) $shopId, $date),
        ]);
    }

    public function history(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($deny = $this->checkPermission($user)) {
            return $deny;
        }
        $shopId = $user->shop_id ?? $user->shop?->id;
        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $query = CashRegisterSession::forShop($shopId)->orderByDesc('register_date');

        if ($request->filled('date_from')) {
            $query->whereDate('register_date', '>=', $request->input('date_from'));
        }
        if ($request->filled('date_to')) {
            $query->whereDate('register_date', '<=', $request->input('date_to'));
        }

        $perPage = (int) $request->input('per_page', 20);
        $paginated = $query->paginate($perPage);

        return response()->json([
            'success' => true,
            'message' => 'Cash register history retrieved.',
            'data'    => $paginated->items(),
            'meta'    => [
                'current_page' => $paginated->currentPage(),
                'last_page'    => $paginated->lastPage(),
                'per_page'     => $paginated->perPage(),
                'total'        => $paginated->total(),
            ],
        ]);
    }
}
