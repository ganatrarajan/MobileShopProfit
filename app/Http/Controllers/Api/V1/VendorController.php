<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreVendorRequest;
use App\Http\Requests\UpdateVendorRequest;
use App\Http\Resources\VendorResource;
use App\Http\Resources\PurchaseResource;
use App\Models\Vendor;
use App\Models\VendorBalanceAdjustment;
use App\Models\Purchase;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class VendorController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        $query = Vendor::forShop($shopId)->withCount('purchases');

        if ($request->filled('search')) {
            $search = $request->input('search');
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                  ->orWhere('phone', 'like', "%{$search}%")
                  ->orWhere('email', 'like', "%{$search}%")
                  ->orWhere('gst_number', 'like', "%{$search}%");
            });
        }

        if ($request->filled('date_from')) {
            $query->whereDate('created_at', '>=', $request->input('date_from'));
        }
        if ($request->filled('date_to')) {
            $query->whereDate('created_at', '<=', $request->input('date_to'));
        }

        $allVendors = (clone $query)->get();
        $totalVendors = $allVendors->count();
        $totalPurchases = (float) $allVendors->sum('total_purchase');
        $totalPaid = (float) $allVendors->sum('total_paid');
        $totalOutstanding = (float) $allVendors->sum('outstanding_amount');

        $sort = $request->input('sort', 'newest');
        match ($sort) {
            'oldest'    => $query->orderBy('created_at', 'asc')->orderBy('id', 'asc'),
            'name_asc'  => $query->orderBy('name', 'asc'),
            'name_desc' => $query->orderBy('name', 'desc'),
            default     => $query->orderBy('created_at', 'desc')->orderBy('id', 'desc'),
        };

        $perPage = (int) $request->input('per_page', 15);
        $vendors = $query->paginate($perPage);

        return response()->json([
            'success' => true,
            'message' => 'Vendors retrieved successfully.',
            'metrics' => [
                'total_vendors' => $totalVendors,
                'total_purchases' => round($totalPurchases, 2),
                'total_paid' => round($totalPaid, 2),
                'total_outstanding' => round($totalOutstanding, 2),
            ],
            'data' => VendorResource::collection($vendors),
            'meta' => [
                'current_page' => $vendors->currentPage(),
                'last_page' => $vendors->lastPage(),
                'per_page' => $vendors->perPage(),
                'total' => $vendors->total(),
            ],
        ]);
    }

    public function store(StoreVendorRequest $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validated();
        $validated['shop_id'] = $shopId;
        $openingBalance = round((float) ($validated['opening_balance'] ?? 0), 2);
        $validated['opening_balance'] = $openingBalance;

        $vendor = Vendor::create($validated);

        if ($openingBalance != 0) {
            VendorBalanceAdjustment::create([
                'shop_id'          => $shopId,
                'vendor_id'        => $vendor->id,
                'type'             => 'opening',
                'amount'           => abs($openingBalance),
                'previous_balance' => 0,
                'new_balance'      => $openingBalance,
                'notes'            => 'Initial opening balance',
                'created_by'       => $user->id,
            ]);
        }

        return response()->json([
            'success' => true,
            'message' => 'Vendor created successfully.',
            'data' => new VendorResource($vendor->load('balanceAdjustments')),
        ], 201);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        $vendor = Vendor::forShop($shopId)->with(['purchases.items.inventoryItem', 'payments', 'balanceAdjustments'])->find($id);

        if (!$vendor) {
            return response()->json(['success' => false, 'message' => 'Vendor not found.'], 404);
        }

        return response()->json([
            'success' => true,
            'message' => 'Vendor details retrieved.',
            'data' => new VendorResource($vendor),
            'purchases' => PurchaseResource::collection($vendor->purchases),
        ]);
    }

    public function update(UpdateVendorRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        $vendor = Vendor::forShop($shopId)->find($id);

        if (!$vendor) {
            return response()->json(['success' => false, 'message' => 'Vendor not found.'], 404);
        }

        $vendor->update($request->validated());

        return response()->json([
            'success' => true,
            'message' => 'Vendor updated successfully.',
            'data' => new VendorResource($vendor->fresh()),
        ]);
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        $vendor = Vendor::forShop($shopId)->find($id);

        if (!$vendor) {
            return response()->json(['success' => false, 'message' => 'Vendor not found.'], 404);
        }

        $vendor->delete();

        return response()->json([
            'success' => true,
            'message' => 'Vendor deleted successfully.',
        ]);
    }

    /**
     * Adjust vendor opening / outstanding balance (add_due, reduce_due, or set).
     */
    public function adjustBalance(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop?->id;

        $vendor = Vendor::forShop($shopId)->find($id);
        if (!$vendor) {
            return response()->json(['success' => false, 'message' => 'Vendor not found.'], 404);
        }

        $validated = $request->validate([
            'type'   => ['required', 'in:add_due,reduce_due,set'],
            'amount' => ['required', 'numeric', 'gt:0'],
            'notes'  => ['nullable', 'string', 'max:500'],
        ]);

        $amount = round((float) $validated['amount'], 2);
        $currentOpening = round((float) ($vendor->opening_balance ?? 0), 2);

        $newOpening = match ($validated['type']) {
            'add_due'    => round($currentOpening + $amount, 2),
            'reduce_due' => round(max(0, $currentOpening - $amount), 2),
            'set'        => $amount,
        };

        $vendor->update(['opening_balance' => $newOpening]);

        VendorBalanceAdjustment::create([
            'shop_id'          => $shopId,
            'vendor_id'        => $vendor->id,
            'type'             => $validated['type'],
            'amount'           => $amount,
            'previous_balance' => $currentOpening,
            'new_balance'      => $newOpening,
            'notes'            => !empty($validated['notes']) ? trim($validated['notes']) : null,
            'created_by'       => $user->id,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Vendor balance adjusted successfully.',
            'data'    => new VendorResource($vendor->fresh(['balanceAdjustments'])),
        ]);
    }
}
