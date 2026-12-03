<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreRepairPartRequest;
use App\Http\Resources\RepairResource;
use App\Models\InventoryItem;
use App\Models\Repair;
use App\Models\RepairPart;
use App\Models\StockMovement;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class RepairPartController extends Controller
{
    /**
     * Add a part to a repair (optionally linked to an inventory item, deducting stock).
     */
    public function store(StoreRepairPartRequest $request, int $repairId): JsonResponse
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
        $qty = (int) ($validated['quantity'] ?? 1);
        $inventoryItemId = !empty($validated['inventory_item_id']) ? (int) $validated['inventory_item_id'] : null;

        try {
            DB::transaction(function () use ($user, $repair, $validated, $qty, $inventoryItemId) {
                if ($inventoryItemId !== null) {
                    $invItem = InventoryItem::forShop($user->shop_id)
                        ->lockForUpdate()
                        ->find($inventoryItemId);

                    if (!$invItem) {
                        throw new \RuntimeException('Selected inventory item not found.', 404);
                    }

                    if ($invItem->current_stock < $qty) {
                        throw new \RuntimeException(
                            "Insufficient stock for {$invItem->name}. Available: {$invItem->current_stock} {$invItem->unit}",
                            422
                        );
                    }

                    $invItem->current_stock = $invItem->current_stock - $qty;
                    $invItem->save();

                    StockMovement::create([
                        'shop_id' => $user->shop_id,
                        'inventory_item_id' => $invItem->id,
                        'movement_type' => 'repair_usage',
                        'quantity' => -$qty,
                        'unit_cost' => $invItem->purchase_price,
                        'reference_type' => 'repair',
                        'reference_id' => $repair->id,
                        'notes' => "Used {$qty} unit(s) in Repair #{$repair->job_number}",
                    ]);
                }

                $repair->parts()->create([
                    'inventory_item_id' => $inventoryItemId,
                    'part_name' => $validated['part_name'],
                    'quantity' => $qty,
                    'cost_price' => isset($validated['cost_price']) ? (float) $validated['cost_price'] : null,
                    'selling_price' => (float) ($validated['selling_price'] ?? 0),
                    'notes' => $validated['notes'] ?? null,
                ]);

                $repair->recalculatePaymentStatus();
            });
        } catch (\RuntimeException $e) {
            $code = in_array($e->getCode(), [404, 422], true) ? $e->getCode() : 422;
            return response()->json([
                'success' => false,
                'message' => $e->getMessage(),
            ], $code);
        }

        return response()->json([
            'success' => true,
            'message' => 'Repair part added successfully.',
            'data' => new RepairResource($repair->fresh(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty'])),
        ], 201);
    }

    /**
     * Update a repair part (and adjust linked inventory stock if quantity/item changed).
     */
    public function update(StoreRepairPartRequest $request, int $partId): JsonResponse
    {
        $user = $request->user();
        $part = RepairPart::whereHas('repair', function ($q) use ($user) {
            $q->where('shop_id', $user->shop_id);
        })->find($partId);

        if (!$part) {
            return response()->json([
                'success' => false,
                'message' => 'Repair part not found or unauthorized.',
            ], 404);
        }

        $validated = $request->validated();
        $repair = $part->repair;
        $oldQty = (int) $part->quantity;
        $newQty = (int) ($validated['quantity'] ?? $oldQty);
        $oldInvId = $part->inventory_item_id ? (int) $part->inventory_item_id : null;
        $newInvId = array_key_exists('inventory_item_id', $validated)
            ? (!empty($validated['inventory_item_id']) ? (int) $validated['inventory_item_id'] : null)
            : $oldInvId;

        try {
            DB::transaction(function () use ($user, $part, $repair, $validated, $oldQty, $newQty, $oldInvId, $newInvId) {
                if ($oldInvId !== null && $oldInvId === $newInvId) {
                    $delta = $newQty - $oldQty;
                    if ($delta !== 0) {
                        $invItem = InventoryItem::forShop($user->shop_id)->lockForUpdate()->find($oldInvId);
                        if ($invItem) {
                            if ($delta > 0 && $invItem->current_stock < $delta) {
                                throw new \RuntimeException(
                                    "Insufficient stock for {$invItem->name}. Available: {$invItem->current_stock} {$invItem->unit}",
                                    422
                                );
                            }
                            $invItem->current_stock = $invItem->current_stock - $delta;
                            $invItem->save();

                            StockMovement::create([
                                'shop_id' => $user->shop_id,
                                'inventory_item_id' => $invItem->id,
                                'movement_type' => $delta > 0 ? 'repair_usage' : 'return',
                                'quantity' => -$delta,
                                'unit_cost' => $invItem->purchase_price,
                                'reference_type' => 'repair',
                                'reference_id' => $repair->id,
                                'notes' => "Updated part qty ({$oldQty} → {$newQty}) in Repair #{$repair->job_number}",
                            ]);
                        }
                    }
                } else {
                    // Restore old inventory item stock if it was linked
                    if ($oldInvId !== null) {
                        $oldInv = InventoryItem::forShop($user->shop_id)->lockForUpdate()->find($oldInvId);
                        if ($oldInv) {
                            $oldInv->current_stock = $oldInv->current_stock + $oldQty;
                            $oldInv->save();
                            StockMovement::create([
                                'shop_id' => $user->shop_id,
                                'inventory_item_id' => $oldInv->id,
                                'movement_type' => 'return',
                                'quantity' => $oldQty,
                                'unit_cost' => $oldInv->purchase_price,
                                'reference_type' => 'repair',
                                'reference_id' => $repair->id,
                                'notes' => "Returned {$oldQty} unit(s) from Repair #{$repair->job_number}",
                            ]);
                        }
                    }

                    // Deduct new inventory item stock if linked
                    if ($newInvId !== null) {
                        $newInv = InventoryItem::forShop($user->shop_id)->lockForUpdate()->find($newInvId);
                        if (!$newInv) {
                            throw new \RuntimeException('Selected inventory item not found.', 404);
                        }
                        if ($newInv->current_stock < $newQty) {
                            throw new \RuntimeException(
                                "Insufficient stock for {$newInv->name}. Available: {$newInv->current_stock} {$newInv->unit}",
                                422
                            );
                        }
                        $newInv->current_stock = $newInv->current_stock - $newQty;
                        $newInv->save();
                        StockMovement::create([
                            'shop_id' => $user->shop_id,
                            'inventory_item_id' => $newInv->id,
                            'movement_type' => 'repair_usage',
                            'quantity' => -$newQty,
                            'unit_cost' => $newInv->purchase_price,
                            'reference_type' => 'repair',
                            'reference_id' => $repair->id,
                            'notes' => "Used {$newQty} unit(s) in Repair #{$repair->job_number}",
                        ]);
                    }
                }

                $part->update([
                    'inventory_item_id' => $newInvId,
                    'part_name' => $validated['part_name'],
                    'quantity' => $newQty,
                    'cost_price' => isset($validated['cost_price']) ? (float) $validated['cost_price'] : null,
                    'selling_price' => (float) ($validated['selling_price'] ?? 0),
                    'notes' => $validated['notes'] ?? null,
                ]);

                $repair->recalculatePaymentStatus();
            });
        } catch (\RuntimeException $e) {
            $code = in_array($e->getCode(), [404, 422], true) ? $e->getCode() : 422;
            return response()->json([
                'success' => false,
                'message' => $e->getMessage(),
            ], $code);
        }

        return response()->json([
            'success' => true,
            'message' => 'Repair part updated successfully.',
            'data' => new RepairResource($repair->fresh(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty'])),
        ]);
    }

    /**
     * Delete a repair part (and restore linked inventory stock if any).
     */
    public function destroy(Request $request, int $partId): JsonResponse
    {
        $user = $request->user();
        $part = RepairPart::whereHas('repair', function ($q) use ($user) {
            $q->where('shop_id', $user->shop_id);
        })->find($partId);

        if (!$part) {
            return response()->json([
                'success' => false,
                'message' => 'Repair part not found or unauthorized.',
            ], 404);
        }

        $repair = $part->repair;

        DB::transaction(function () use ($user, $part, $repair) {
            if ($part->inventory_item_id) {
                $invItem = InventoryItem::forShop($user->shop_id)->lockForUpdate()->find($part->inventory_item_id);
                if ($invItem) {
                    $qty = (int) $part->quantity;
                    $invItem->current_stock = $invItem->current_stock + $qty;
                    $invItem->save();

                    StockMovement::create([
                        'shop_id' => $user->shop_id,
                        'inventory_item_id' => $invItem->id,
                        'movement_type' => 'return',
                        'quantity' => $qty,
                        'unit_cost' => $invItem->purchase_price,
                        'reference_type' => 'repair',
                        'reference_id' => $repair->id,
                        'notes' => "Restored {$qty} unit(s) after removing part from Repair #{$repair->job_number}",
                    ]);
                }
            }

            $part->delete();
            $repair->recalculatePaymentStatus();
        });

        return response()->json([
            'success' => true,
            'message' => 'Repair part deleted successfully.',
            'data' => new RepairResource($repair->fresh(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty'])),
        ]);
    }
}
