<?php

namespace App\Http\Controllers\Api\V1\Admin;

use App\Http\Controllers\Controller;
use App\Models\InventoryItem;
use App\Traits\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminInventoryController extends Controller
{
    use ApiResponse;

    /**
     * Get paginated inventory items across all shops with search, filters, sorting, and date range.
     */
    public function index(Request $request): JsonResponse
    {
        $query = InventoryItem::withoutGlobalScope('shop')->with(['shop']);

        if ($request->filled('search')) {
            $search = $request->search;
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                  ->orWhere('sku', 'like', "%{$search}%")
                  ->orWhere('category', 'like', "%{$search}%")
                  ->orWhere('brand', 'like', "%{$search}%")
                  ->orWhere('model', 'like', "%{$search}%")
                  ->orWhereHas('shop', function ($sq) use ($search) {
                      $sq->where('name', 'like', "%{$search}%");
                  });
            });
        }

        if ($request->filled('shop_id')) {
            $query->where('shop_id', $request->shop_id);
        }

        if ($request->filled('category')) {
            $query->where('category', $request->category);
        }

        if ($request->filled('date_from')) {
            $query->whereDate('created_at', '>=', $request->date_from);
        }

        if ($request->filled('date_to')) {
            $query->whereDate('created_at', '<=', $request->date_to);
        }

        $stockStatus = $request->input('stock_status');
        if ($stockStatus === 'in_stock') {
            $query->whereRaw('current_stock > minimum_stock');
        } elseif ($stockStatus === 'low_stock' || $request->boolean('low_stock')) {
            $query->whereRaw('current_stock <= minimum_stock AND current_stock > 0');
        } elseif ($stockStatus === 'out_of_stock' || $request->boolean('out_of_stock')) {
            $query->where('current_stock', '<=', 0);
        }

        // Summary metrics
        $totalItemsCount = (clone $query)->count();
        $totalUnitsCount = (int) (clone $query)->sum('current_stock');
        $lowStockCount = (clone $query)->whereRaw('current_stock <= minimum_stock AND current_stock > 0')->count();
        $outOfStockCount = (clone $query)->where('current_stock', '<=', 0)->count();
        $totalStockValue = (float) (clone $query)->selectRaw('SUM(current_stock * purchase_price) as val')->value('val');
        $totalSellingValue = (float) (clone $query)->selectRaw('SUM(current_stock * selling_price) as val')->value('val');

        $sort = $request->input('sort', 'newest');
        match ($sort) {
            'oldest'           => $query->orderBy('created_at', 'asc')->orderBy('id', 'asc'),
            'recently_updated' => $query->orderBy('updated_at', 'desc')->orderBy('id', 'desc'),
            'stock_desc'       => $query->orderBy('current_stock', 'desc')->orderBy('id', 'desc'),
            'stock_asc'        => $query->orderBy('current_stock', 'asc')->orderBy('id', 'desc'),
            'price_desc'       => $query->orderBy('selling_price', 'desc')->orderBy('id', 'desc'),
            'price_asc'        => $query->orderBy('selling_price', 'asc')->orderBy('id', 'desc'),
            default            => $query->orderBy('created_at', 'desc')->orderBy('id', 'desc'),
        };

        $perPage = max(1, min(200, (int) $request->input('per_page', 25)));
        $items = $query->paginate($perPage);

        $categories = InventoryItem::withoutGlobalScope('shop')
            ->when($request->filled('shop_id'), fn ($q) => $q->where('shop_id', $request->shop_id))
            ->whereNotNull('category')
            ->where('category', '!=', '')
            ->distinct()
            ->orderBy('category')
            ->pluck('category')
            ->values();

        $responseData = $items->toArray();
        $responseData['categories'] = $categories;
        $responseData['summary'] = [
            'total_items_count'   => $totalItemsCount,
            'total_units_count'   => $totalUnitsCount,
            'low_stock_count'     => $lowStockCount,
            'out_of_stock_count'  => $outOfStockCount,
            'total_stock_value'   => round($totalStockValue, 2),
            'total_selling_value' => round($totalSellingValue, 2),
        ];

        return $this->successResponse($responseData, 'Inventory stock list retrieved');
    }

    /**
     * Get single inventory item details with stock movement history.
     */
    public function show($id): JsonResponse
    {
        $item = InventoryItem::withoutGlobalScope('shop')
            ->with(['shop', 'stockMovements', 'serials'])
            ->find($id);

        if (! $item) {
            return $this->errorResponse('Inventory item not found', 404);
        }

        return $this->successResponse($item, 'Inventory item details retrieved');
    }
}
