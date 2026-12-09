<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreRepairPaymentRequest;
use App\Http\Resources\RepairPaymentResource;
use App\Http\Resources\RepairResource;
use App\Models\Repair;
use App\Models\RepairPayment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class RepairPaymentController extends Controller
{
    /**
     * Display payments for a repair.
     */
    public function index(Request $request, int $repairId): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)->find($repairId);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        $payments = $repair->payments()->with('creator')->orderBy('id', 'desc')->get();

        return response()->json([
            'success' => true,
            'data' => RepairPaymentResource::collection($payments),
        ]);
    }

    /**
     * Store a payment / advance against a repair.
     */
    public function store(StoreRepairPaymentRequest $request, int $repairId): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)->find($repairId);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        $validated = $request->validated();

        $payment = RepairPayment::create([
            'shop_id' => $user->shop_id,
            'repair_id' => $repair->id,
            'amount' => (float) $validated['amount'],
            'payment_method' => $validated['payment_method'],
            'payment_date' => $validated['payment_date'] ?? now(),
            'notes' => $validated['notes'] ?? null,
            'created_by' => $user->id,
        ]);

        $repair->recalculatePaymentStatus();

        if ($repair->fresh()->amount_due > 0 && array_key_exists('payment_due_date', $validated)) {
            $repair->payment_due_date = $validated['payment_due_date'] ?: null;
            $repair->save();
        }

        return response()->json([
            'success' => true,
            'message' => 'Payment recorded successfully.',
            'data' => new RepairResource($repair->fresh(['customer', 'device', 'parts', 'payments.creator', 'creator'])),
        ], 201);
    }

    /**
     * Update notes on an existing repair payment.
     */
    public function updateNote(Request $request, int $repairId, int $paymentId): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)->find($repairId);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        $payment = RepairPayment::where('repair_id', $repair->id)->where('id', $paymentId)->first();
        if (!$payment) {
            return response()->json([
                'success' => false,
                'message' => 'Payment record not found.',
            ], 404);
        }

        $validated = $request->validate([
            'notes' => ['nullable', 'string', 'max:500'],
        ]);

        $payment->notes = isset($validated['notes']) && trim($validated['notes']) !== '' ? trim($validated['notes']) : null;
        $payment->save();

        return response()->json([
            'success' => true,
            'message' => 'Payment note updated successfully.',
            'data' => new RepairResource($repair->fresh(['customer', 'device', 'parts', 'payments.creator', 'creator'])),
        ]);
    }
}