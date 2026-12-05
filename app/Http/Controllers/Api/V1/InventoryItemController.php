<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\AddStockRequest;
use App\Http\Requests\StockAdjustmentRequest;
use App\Http\Requests\StoreInventoryItemRequest;
use App\Http\Requests\UpdateInventoryItemRequest;
use App\Http\Resources\InventoryItemResource;
use App\Http\Resources\StockMovementResource;
use App\Models\InventoryCustomOption;
use App\Models\InventoryItem;
use App\Models\InventorySerial;
use App\Models\StockMovement;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;

class InventoryItemController extends Controller
{
    /**
     * Get inventory listing with metrics
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        $query = InventoryItem::forShop($shopId)->where('is_active', true)->with(['serials']);

        // Search by name, SKU, brand, model, or serial/IMEI
        if ($request->filled('search')) {
            $search = $request->input('search');
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                  ->orWhere('sku', 'like', "%{$search}%")
                  ->orWhere('brand', 'like', "%{$search}%")
                  ->orWhere('model', 'like', "%{$search}%")
                  ->orWhereHas('serials', function ($sq) use ($search) {
                      $sq->where('imei1', 'like', "%{$search}%")
                        ->orWhere('imei2', 'like', "%{$search}%")
                        ->orWhere('serial_number', 'like', "%{$search}%");
                  });
            });
        }

        // Filter by item_type (mobile, spare_part, accessory, other)
        if ($request->filled('item_type') && $request->input('item_type') !== 'all') {
            $query->where('item_type', $request->input('item_type'));
        }

        // Filter by category
        if ($request->filled('category') && $request->input('category') !== 'all') {
            $query->where('category', $request->input('category'));
        }

        // Filter by brand
        if ($request->filled('brand') && $request->input('brand') !== 'all') {
            $query->where('brand', $request->input('brand'));
        }

        // Filter by stock status
        if ($request->filled('stock_status')) {
            $status = $request->input('stock_status');
            if ($status === 'low_stock') {
                $query->whereRaw('current_stock <= minimum_stock AND current_stock > 0');
            } elseif ($status === 'out_of_stock') {
                $query->where('current_stock', '<=', 0);
            } elseif ($status === 'in_stock') {
                $query->where('current_stock', '>', 0);
            }
        }

        // Filter by added date range
        if ($request->filled('date_from')) {
            $query->whereDate('created_at', '>=', $request->input('date_from'));
        }
        if ($request->filled('date_to')) {
            $query->whereDate('created_at', '<=', $request->input('date_to'));
        }

        // Calculate summary metrics for the shop
        $totalItems = InventoryItem::forShop($shopId)->where('is_active', true)->count();
        $lowStockCount = InventoryItem::forShop($shopId)->where('is_active', true)->whereRaw('current_stock <= minimum_stock AND current_stock > 0')->count();
        $outOfStockCount = InventoryItem::forShop($shopId)->where('is_active', true)->where('current_stock', '<=', 0)->count();
        $totalStockValue = (float) InventoryItem::forShop($shopId)->where('is_active', true)->selectRaw('SUM(current_stock * purchase_price) as total_val')->value('total_val');

        $perPage = (int) $request->input('per_page', 15);

        $sort = $request->input('sort', 'newest');
        switch ($sort) {
            case 'oldest':
                $query->orderBy('created_at', 'asc')->orderBy('id', 'asc');
                break;
            case 'name_asc':
                $query->orderBy('name', 'asc');
                break;
            case 'name_desc':
                $query->orderBy('name', 'desc');
                break;
            case 'price_high':
                $query->orderBy('selling_price', 'desc');
                break;
            case 'price_low':
                $query->orderBy('selling_price', 'asc');
                break;
            case 'stock_high':
                $query->orderBy('current_stock', 'desc');
                break;
            case 'stock_low':
                $query->orderBy('current_stock', 'asc');
                break;
            case 'recently_updated':
                $query->orderBy('updated_at', 'desc')->orderBy('id', 'desc');
                break;
            case 'newest':
            default:
                $query->orderBy('created_at', 'desc')->orderBy('id', 'desc');
                break;
        }

        $items = $query->paginate($perPage);

        $categories = InventoryItem::forShop($shopId)
            ->where('is_active', true)
            ->whereNotNull('category')
            ->where('category', '!=', '')
            ->distinct()
            ->orderBy('category')
            ->pluck('category')
            ->values();

        $brands = InventoryItem::forShop($shopId)
            ->where('is_active', true)
            ->whereNotNull('brand')
            ->where('brand', '!=', '')
            ->distinct()
            ->orderBy('brand')
            ->pluck('brand')
            ->values();

        return response()->json([
            'success' => true,
            'message' => 'Inventory items retrieved successfully.',
            'metrics' => [
                'total_items' => $totalItems,
                'low_stock_count' => $lowStockCount,
                'out_of_stock_count' => $outOfStockCount,
                'total_stock_value' => round($totalStockValue, 2),
            ],
            'categories' => $categories,
            'brands' => $brands,
            'data' => InventoryItemResource::collection($items->items()),
            'meta' => [
                'current_page' => $items->currentPage(),
                'last_page' => $items->lastPage(),
                'per_page' => $items->perPage(),
                'total' => $items->total(),
            ],
        ]);
    }

    /**
     * Store a new inventory item
     */
    public function store(StoreInventoryItemRequest $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        if (!$shopId) {
            return response()->json(['message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validated();

        // Mobile IMEI requirement check
        $openingStock = isset($validated['opening_stock']) ? (int)$validated['opening_stock'] : (isset($validated['current_stock']) ? (int)$validated['current_stock'] : 0);
        if (($validated['item_type'] ?? '') === 'mobile') {
            if ($openingStock > 0 && empty($validated['imei1'])) {
                return response()->json([
                    'success' => false,
                    'message' => 'Primary IMEI 1 is required when adding initial stock for mobile phones.',
                    'errors' => ['imei1' => ['Primary IMEI 1 is required for mobile phones.']],
                ], 422);
            }
            if ($openingStock > 1) {
                return response()->json([
                    'success' => false,
                    'message' => 'For mobile phones, initial stock must be 1 unit per unique IMEI (or 0 and added via incoming stock/purchase).',
                    'errors' => ['opening_stock' => ['Mobile stock must be 1 unit per unique IMEI.']],
                ], 422);
            }
        }

        // Duplicate IMEI / Serial check against active in-stock items
        $imeisToCheck = array_filter([
            $validated['imei1'] ?? null,
            $validated['imei2'] ?? null,
            $validated['serial_number'] ?? null,
        ]);

        foreach ($imeisToCheck as $imei) {
            $existing = InventorySerial::forShop($shopId)
                ->where('status', 'available')
                ->where(function ($q) use ($imei) {
                    $q->where('imei1', $imei)
                      ->orWhere('imei2', $imei)
                      ->orWhere('serial_number', $imei);
                })
                ->with('inventoryItem:id,name')
                ->first();

            if ($existing) {
                $itemName = $existing->inventoryItem ? " ({$existing->inventoryItem->name})" : '';
                return response()->json([
                    'success' => false,
                    'message' => "IMEI/Serial '{$imei}' is already in stock in this shop{$itemName}. Cannot add duplicate until the current unit is sold.",
                    'errors' => ['imei1' => ["IMEI/Serial '{$imei}' is already in stock in this shop."]],
                ], 422);
            }
        }

        $item = DB::transaction(function () use ($shopId, $validated) {
            $openingStock = isset($validated['opening_stock']) ? (int)$validated['opening_stock'] : (isset($validated['current_stock']) ? (int)$validated['current_stock'] : 0);

            $item = InventoryItem::create([
                'shop_id' => $shopId,
                'name' => $validated['name'],
                'category' => $validated['category'] ?? 'General',
                'brand' => $validated['brand'] ?? null,
                'model' => $validated['model'] ?? null,
                'sku' => $validated['sku'] ?? null,
                'item_type' => $validated['item_type'],
                'purchase_price' => $validated['purchase_price'],
                'selling_price' => $validated['selling_price'],
                'tax_rate' => $validated['tax_rate'] ?? 0,
                'tax_type' => $validated['tax_type'] ?? 'exclusive',
                'opening_stock' => $openingStock,
                'current_stock' => $openingStock,
                'minimum_stock' => $validated['minimum_stock'] ?? 2,
                'unit' => $validated['unit'] ?? 'pcs',
                'description' => $validated['description'] ?? null,
                'is_active' => true,
            ]);

            // Save IMEI / Serial if provided
            if (!empty($validated['imei1']) || !empty($validated['serial_number'])) {
                InventorySerial::create([
                    'shop_id' => $shopId,
                    'inventory_item_id' => $item->id,
                    'imei1' => $validated['imei1'] ?? null,
                    'imei2' => $validated['imei2'] ?? null,
                    'serial_number' => $validated['serial_number'] ?? null,
                    'status' => 'available',
                ]);
            }

            // Create Opening Stock Movement if opening stock > 0
            if ($openingStock > 0) {
                StockMovement::create([
                    'shop_id' => $shopId,
                    'inventory_item_id' => $item->id,
                    'movement_type' => 'opening_stock',
                    'quantity' => $openingStock,
                    'unit_cost' => $validated['purchase_price'],
                    'notes' => 'Initial opening stock upon creation',
                ]);
            }

            return $item;
        });

        $item->load(['serials', 'stockMovements']);

        return response()->json([
            'success' => true,
            'message' => 'Inventory item created successfully.',
            'data' => new InventoryItemResource($item),
        ], 201);
    }

    /**
     * Get single inventory item details
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->with(['serials', 'stockMovements'])->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        return response()->json([
            'success' => true,
            'message' => 'Inventory item retrieved successfully.',
            'data' => new InventoryItemResource($item),
        ]);
    }

    /**
     * Update an inventory item
     */
    public function update(UpdateInventoryItemRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        $validated = $request->validated();
        $item->update($validated);

        if (array_key_exists('imei1', $validated) || array_key_exists('imei2', $validated) || array_key_exists('serial_number', $validated)) {
            $serial = $item->serials()->where('status', 'available')->first() ?? $item->serials()->first();
            if ($serial) {
                $serialUpdates = [];
                if (array_key_exists('imei1', $validated)) $serialUpdates['imei1'] = $validated['imei1'];
                if (array_key_exists('imei2', $validated)) $serialUpdates['imei2'] = $validated['imei2'];
                if (array_key_exists('serial_number', $validated)) $serialUpdates['serial_number'] = $validated['serial_number'];
                $serial->update($serialUpdates);
            } else if (!empty($validated['imei1']) || !empty($validated['imei2']) || !empty($validated['serial_number'])) {
                InventorySerial::create([
                    'shop_id' => $shopId,
                    'inventory_item_id' => $item->id,
                    'imei1' => $validated['imei1'] ?? null,
                    'imei2' => $validated['imei2'] ?? null,
                    'serial_number' => $validated['serial_number'] ?? null,
                    'status' => 'available',
                ]);
            }
        }

        $item->load(['serials', 'stockMovements']);

        return response()->json([
            'success' => true,
            'message' => 'Inventory item updated successfully.',
            'data' => new InventoryItemResource($item),
        ]);
    }

    /**
     * Delete an inventory item
     */
    public function destroy(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        if ($user->role !== 'owner') {
            return response()->json([
                'success' => false,
                'message' => 'Only the shop owner can delete inventory items.',
            ], 403);
        }

        if (empty($user->security_pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Please set up a 4-digit Security PIN in Settings before deleting stock items.',
                'requires_pin_setup' => true,
            ], 422);
        }

        $pin = $request->input('security_pin');
        if (empty($pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Security PIN is required to delete stock item.',
                'requires_pin' => true,
            ], 422);
        }

        if (!Hash::check($pin, $user->security_pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Invalid Security PIN.',
            ], 422);
        }

        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        $item->delete();

        return response()->json([
            'success' => true,
            'message' => 'Inventory item deleted successfully.',
        ]);
    }

    /**
     * Add stock to an item (Purchase/Incoming)
     */
    public function addStock(AddStockRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        $validated = $request->validated();

        $qty = (int) $validated['quantity'];
        if ($item->item_type === 'mobile') {
            if (empty($validated['imei1'])) {
                return response()->json([
                    'success' => false,
                    'message' => 'Primary IMEI 1 is required for mobile phones. Stock cannot be added without IMEI.',
                    'errors' => ['imei1' => ['Primary IMEI 1 is required for mobile phones.']],
                ], 422);
            }
            if ($qty > 1) {
                return response()->json([
                    'success' => false,
                    'message' => 'For mobile phones, please add stock 1 unit at a time with its unique IMEI.',
                    'errors' => ['quantity' => ['Mobile stock must be added 1 unit per unique IMEI.']],
                ], 422);
            }
        }

        // Check if IMEI 1, IMEI 2, or Serial is already in stock in this shop
        $imeisToCheck = array_filter([
            $validated['imei1'] ?? null,
            $validated['imei2'] ?? null,
            $validated['serial_number'] ?? null,
        ]);

        foreach ($imeisToCheck as $imei) {
            $existing = InventorySerial::forShop($shopId)
                ->where('status', 'available')
                ->where(function ($q) use ($imei) {
                    $q->where('imei1', $imei)
                      ->orWhere('imei2', $imei)
                      ->orWhere('serial_number', $imei);
                })
                ->with('inventoryItem:id,name')
                ->first();

            if ($existing) {
                $itemName = $existing->inventoryItem ? " ({$existing->inventoryItem->name})" : '';
                return response()->json([
                    'success' => false,
                    'message' => "IMEI/Serial '{$imei}' is already in stock in this shop{$itemName}. Cannot add duplicate until the current unit is sold.",
                ], 422);
            }
        }

        $qty = (int) $validated['quantity'];
        $unitCost = isset($validated['unit_cost']) ? (float) $validated['unit_cost'] : (float) $item->purchase_price;

        DB::transaction(function () use ($shopId, $item, $qty, $unitCost, $validated) {
            $item->increment('current_stock', $qty);
            if ($item->opening_stock === null) { $item->update(['opening_stock' => max(0, $item->current_stock - $qty)]); }

            if (isset($validated['unit_cost'])) {
                $item->update(['purchase_price' => $unitCost]);
            }

            StockMovement::create([
                'shop_id' => $shopId,
                'inventory_item_id' => $item->id,
                'movement_type' => 'purchase',
                'quantity' => $qty,
                'unit_cost' => $unitCost,
                'notes' => $validated['notes'] ?? 'Added stock purchase',
            ]);

            if (!empty($validated['imei1']) || !empty($validated['serial_number'])) {
                InventorySerial::create([
                    'shop_id' => $shopId,
                    'inventory_item_id' => $item->id,
                    'imei1' => $validated['imei1'] ?? null,
                    'imei2' => $validated['imei2'] ?? null,
                    'serial_number' => $validated['serial_number'] ?? null,
                    'status' => 'available',
                ]);
            }
        });

        $item->refresh();
        $item->load(['serials', 'stockMovements']);

        return response()->json([
            'success' => true,
            'message' => "Successfully added {$qty} stock to {$item->name}.",
            'data' => new InventoryItemResource($item),
        ]);
    }

    /**
     * Adjust stock (Damaged, Return, Lost, Correction)
     */
    public function adjustStock(StockAdjustmentRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        $validated = $request->validated();
        $qty = (int) $validated['quantity'];
        $adjType = $validated['adjustment_type'];

        // Determine stock direction: damaged/lost are deductions (negative), return is addition (positive), correction uses quantity sign
        $changeQty = $qty;
        if (in_array($adjType, ['damaged', 'lost']) && $qty > 0) {
            $changeQty = -$qty;
        }

        // Prevent negative stock
        if ($item->current_stock + $changeQty < 0) {
            return response()->json(['message' => "Insufficient stock. Cannot adjust below 0. Current stock: {$item->current_stock}."], 422);
        }

        DB::transaction(function () use ($shopId, $item, $changeQty, $adjType, $validated) {
            if ($changeQty > 0) {
                $item->increment('current_stock', $changeQty);
            } else {
                $item->decrement('current_stock', abs($changeQty));
            }

            StockMovement::create([
                'shop_id' => $shopId,
                'inventory_item_id' => $item->id,
                'movement_type' => $adjType,
                'quantity' => $changeQty,
                'unit_cost' => $item->purchase_price,
                'notes' => $validated['notes'],
            ]);
        });

        $item->refresh();
        $item->load(['serials', 'stockMovements']);

        return response()->json([
            'success' => true,
            'message' => "Stock adjusted successfully. Current stock: {$item->current_stock}.",
            'data' => new InventoryItemResource($item),
        ]);
    }

    /**
     * Get stock movements history for an item
     */
    public function movements(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $item = InventoryItem::forShop($shopId)->find($id);

        if (!$item) {
            return response()->json(['message' => 'Inventory item not found.'], 404);
        }

        $movements = StockMovement::forShop($shopId)
            ->where('inventory_item_id', $id)
            ->orderBy('created_at', 'desc')
            ->get();

        return response()->json([
            'success' => true,
            'message' => 'Stock movements retrieved successfully.',
            'data' => StockMovementResource::collection($movements),
        ]);
    }

    /**
     * Check if an IMEI/Serial is currently in stock for the current shop.
     */
    public function checkImei(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;
        $imei = trim($request->input('imei', ''));

        if (empty($imei)) {
            return response()->json(['in_stock' => false]);
        }

        $existing = InventorySerial::forShop($shopId)
            ->where('status', 'available')
            ->where(function ($q) use ($imei) {
                $q->where('imei1', $imei)
                  ->orWhere('imei2', $imei)
                  ->orWhere('serial_number', $imei);
            })
            ->with('inventoryItem:id,name,brand,model,current_stock')
            ->first();

        if ($existing) {
            $itemName = $existing->inventoryItem ? $existing->inventoryItem->name : 'an inventory item';
            return response()->json([
                'in_stock' => true,
                'message' => "IMEI/Serial '{$imei}' is already in stock for this shop ({$itemName}). It must be sold or removed before adding again.",
                'item' => $existing->inventoryItem,
            ]);
        }

        return response()->json([
            'in_stock' => false,
            'message' => 'IMEI is available to add.',
        ]);
    }

    /**
     * Get saved custom dropdown options for the current shop account.
     */
    public function getCustomOptions(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        $grouped = [
            'accessory_category' => [],
            'spare_part_category' => [],
            'mobile_brand' => [],
            'mobile_model' => [],
        ];

        if (!$shopId || !Schema::hasTable('inventory_custom_options')) {
            return response()->json([
                'success' => true,
                'data' => $grouped,
            ]);
        }

        $rows = InventoryCustomOption::where('shop_id', $shopId)
            ->orderByDesc('id')
            ->get(['option_type', 'parent_key', 'value']);

        $modelsByBrand = [];
        foreach ($rows as $row) {
            if ($row->option_type === 'mobile_model') {
                $brandKey = strtolower(trim((string) ($row->parent_key ?? '')));
                if ($brandKey !== '') {
                    $modelsByBrand[$brandKey] ??= [];
                    if (!in_array($row->value, $modelsByBrand[$brandKey], true)) {
                        $modelsByBrand[$brandKey][] = $row->value;
                    }
                }
            } elseif (array_key_exists($row->option_type, $grouped)) {
                if (!in_array($row->value, $grouped[$row->option_type], true)) {
                    $grouped[$row->option_type][] = $row->value;
                }
            }
        }

        $grouped['mobile_model'] = $modelsByBrand;

        return response()->json([
            'success' => true,
            'data' => $grouped,
        ]);
    }

    /**
     * Store a custom dropdown option for the current shop account.
     */
    public function storeCustomOption(Request $request): JsonResponse
    {
        $user = $request->user();
        $shopId = $user->shop_id ?? $user->shop->id ?? null;

        if (!$shopId) {
            return response()->json(['success' => false, 'message' => 'No active shop associated with user.'], 400);
        }

        $validated = $request->validate([
            'option_type' => 'required|in:accessory_category,spare_part_category,mobile_brand,mobile_model',
            'parent_key' => 'nullable|string|max:120',
            'value' => 'required|string|max:150',
        ]);

        if (!Schema::hasTable('inventory_custom_options')) {
            return response()->json(['success' => true, 'message' => 'Saved locally.']);
        }

        $optionType = $validated['option_type'];
        $parentKey = isset($validated['parent_key']) && trim($validated['parent_key']) !== ''
            ? strtolower(trim($validated['parent_key']))
            : null;
        $value = trim($validated['value']);

        $exists = InventoryCustomOption::where('shop_id', $shopId)
            ->where('option_type', $optionType)
            ->when($parentKey !== null, fn ($q) => $q->where('parent_key', $parentKey), fn ($q) => $q->whereNull('parent_key'))
            ->whereRaw('LOWER(value) = ?', [strtolower($value)])
            ->exists();

        if (!$exists) {
            InventoryCustomOption::create([
                'shop_id' => $shopId,
                'option_type' => $optionType,
                'parent_key' => $parentKey,
                'value' => $value,
                'created_by' => $user->id,
            ]);
        }

        return response()->json([
            'success' => true,
            'message' => 'Custom option saved.',
        ]);
    }
}