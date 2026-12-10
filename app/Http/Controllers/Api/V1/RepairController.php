<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreRepairRequest;
use App\Http\Requests\UpdateRepairRequest;
use App\Http\Requests\UpdateRepairStatusRequest;
use App\Http\Resources\RepairResource;
use App\Models\Customer;
use App\Models\Device;
use App\Models\Repair;
use App\Models\RepairPayment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Log;

class RepairController extends Controller
{
    /**
     * Display a paginated listing of repairs for the authenticated user's shop.
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        if (!$user->shop_id) {
            return response()->json([
                'success' => false,
                'message' => 'User is not associated with any shop.',
            ], 403);
        }

        if ($user->role !== 'owner' && !$user->hasPermission('repairs')) {
            return response()->json([
                'success' => false,
                'message' => 'You do not have permission to access the Repairs module.',
            ], 403);
        }

        $query = Repair::forShop($user->shop_id)
            ->with(['customer', 'device', 'technician', 'parts', 'payments', 'creator.staff', 'warranty']);

        if ($request->filled('technician_id')) {
            $query->where('technician_id', $request->input('technician_id'));
        }

        if ($request->filled('search')) {
            $search = $request->input('search');
            $query->where(function ($q) use ($search) {
                $q->where('job_number', 'like', "%{$search}%")
                  ->orWhere('problem_description', 'like', "%{$search}%")
                  ->orWhereHas('customer', function ($cq) use ($search) {
                      $cq->where('name', 'like', "%{$search}%")
                         ->orWhere('mobile', 'like', "%{$search}%");
                  })
                  ->orWhereHas('device', function ($dq) use ($search) {
                      $dq->where('model', 'like', "%{$search}%")
                         ->orWhere('brand', 'like', "%{$search}%")
                         ->orWhere('imei_1', 'like', "%{$search}%")
                         ->orWhere('imei_2', 'like', "%{$search}%")
                         ->orWhere('serial_number', 'like', "%{$search}%");
                  });
            });
        }

        // Filter by Status (accepts both 'repair_status' and 'status')
        $statusParam = $request->input('repair_status') ?? $request->input('status');
        if (!empty($statusParam) && $statusParam !== 'all') {
            $query->where('repair_status', $statusParam);
        }

        // Filter by Payment / Due Status
        if ($request->filled('payment_status') && $request->input('payment_status') !== 'all') {
            $paymentStatus = $request->input('payment_status');
            if ($paymentStatus === 'due' || $paymentStatus === 'unpaid') {
                $query->where('amount_due', '>', 0);
            } elseif ($paymentStatus === 'paid') {
                $query->where('amount_due', '<=', 0);
            }
        }

        if ($request->filled('customer_id')) {
            $query->where('customer_id', $request->input('customer_id'));
        }

        // Filter by Period presets
        if ($request->filled('period') && $request->input('period') !== 'all_time') {
            $period = $request->input('period');
            $now = \Carbon\Carbon::now();
            if ($period === 'today') {
                $query->whereDate('date_received', $now->toDateString());
            } elseif ($period === 'yesterday') {
                $query->whereDate('date_received', $now->copy()->subDay()->toDateString());
            } elseif ($period === 'this_week') {
                $query->whereBetween('date_received', [$now->copy()->startOfWeek()->toDateString(), $now->copy()->endOfWeek()->toDateString()]);
            } elseif ($period === 'this_month') {
                $query->whereBetween('date_received', [$now->copy()->startOfMonth()->toDateString(), $now->copy()->endOfMonth()->toDateString()]);
            } elseif ($period === 'last_month') {
                $query->whereBetween('date_received', [$now->copy()->subMonth()->startOfMonth()->toDateString(), $now->copy()->subMonth()->endOfMonth()->toDateString()]);
            } elseif ($period === 'this_year') {
                $query->whereBetween('date_received', [$now->copy()->startOfYear()->toDateString(), $now->copy()->endOfYear()->toDateString()]);
            }
        }

        if ($request->filled('date_from')) {
            $query->whereDate('date_received', '>=', $request->input('date_from'));
        }

        if ($request->filled('date_to')) {
            $query->whereDate('date_received', '<=', $request->input('date_to'));
        }

        $sort = $request->input('sort', 'newest');
        switch ($sort) {
            case 'oldest':
                $query->orderBy('id', 'asc');
                break;
            case 'cost_high':
                $query->orderBy('final_cost', 'desc');
                break;
            case 'newest':
            default:
                $query->orderBy('id', 'desc');
                break;
        }

        $repairs = $query->paginate($request->input('per_page', 15));

        return response()->json([
            'success' => true,
            'data' => RepairResource::collection($repairs),
            'meta' => [
                'current_page' => $repairs->currentPage(),
                'last_page' => $repairs->lastPage(),
                'per_page' => $repairs->perPage(),
                'total' => $repairs->total(),
            ],
        ]);
    }

    /**
     * Store a new repair job card.
     */
    public function store(StoreRepairRequest $request): JsonResponse
    {
        $user = $request->user();
        if (!$user->shop_id) {
            return response()->json([
                'success' => false,
                'message' => 'User is not associated with any shop.',
            ], 403);
        }

        $validated = $request->validated();

        // Validate customer ownership
        $customer = Customer::where('shop_id', $user->shop_id)->find($validated['customer_id']);
        if (!$customer) {
            return response()->json([
                'success' => false,
                'message' => 'Selected customer does not belong to your shop.',
            ], 422);
        }

        // Validate device ownership and customer relation
        $device = Device::where('shop_id', $user->shop_id)
            ->where('customer_id', $customer->id)
            ->find($validated['device_id']);

        if (!$device) {
            return response()->json([
                'success' => false,
                'message' => 'Selected device does not belong to this customer or shop.',
            ], 422);
        }

        if (!empty($validated['technician_id'])) {
            $tech = \App\Models\Technician::forShop($user->shop_id)->find($validated['technician_id']);
            if (!$tech || !$tech->is_active) {
                return response()->json([
                    'success' => false,
                    'message' => 'Selected technician is inactive or does not belong to your shop.',
                ], 422);
            }
        }

        $devicePhoto = $this->processPhoto($request, $validated['device_photo_front'] ?? $validated['device_photo'] ?? null, 'device_photo', 'front');
        $devicePhotoBack = $this->processPhoto($request, $validated['device_photo_back'] ?? null, 'device_photo_back', 'back');
        $customerPhoto = $this->processPhoto($request, $validated['customer_photo'] ?? null, 'customer_photo', 'customer');

        try {
            $repair = DB::transaction(function () use ($user, $validated, $devicePhoto, $devicePhotoBack, $customerPhoto) {
                // Generate per-shop unique job card number collision-safely
                $lastJob = Repair::withTrashed()->forShop($user->shop_id)
                    ->where('job_number', 'like', 'JOB-%')
                    ->orderBy('id', 'desc')
                    ->value('job_number');

                $seq = 1;
                if ($lastJob && preg_match('/JOB-(\d+)/', $lastJob, $m)) {
                    $seq = ((int) $m[1]) + 1;
                }

                do {
                    $jobNumber = 'JOB-' . str_pad($seq, 6, '0', STR_PAD_LEFT);
                    $exists = Repair::withTrashed()->forShop($user->shop_id)->where('job_number', $jobNumber)->exists();
                    if ($exists) {
                        $seq++;
                    }
                } while ($exists);

                $estimatedCost = (float) ($validated['estimated_cost'] ?? 0);
                $finalCost = (float) ($validated['final_cost'] ?? 0);
                $costToUse = $finalCost > 0 ? $finalCost : $estimatedCost;

                $repair = Repair::create([
                    'shop_id' => $user->shop_id,
                    'customer_id' => $validated['customer_id'],
                    'device_id' => $validated['device_id'],
                    'technician_id' => $validated['technician_id'] ?? null,
                    'technician_earning' => (float) ($validated['technician_earning'] ?? 0),
                    'job_number' => $jobNumber,
                    'date_received' => $validated['date_received'] ?? now()->toDateString(),
                    'expected_delivery_date' => $validated['expected_delivery_date'] ?? null,
                    'expected_delivery_time' => $validated['expected_delivery_time'] ?? null,
                    'problem_description' => $validated['problem_description'],
                    'device_condition' => $validated['device_condition'] ?? [],
                    'condition_notes' => $validated['condition_notes'] ?? null,
                    'accessories_received' => $validated['accessories_received'] ?? [],
                    'accessories_notes' => $validated['accessories_notes'] ?? null,
                    'pin_passcode' => $validated['pin_passcode'] ?? null,
                    'device_photo' => $devicePhoto,
                    'device_photo_back' => $devicePhotoBack,
                    'customer_photo' => $customerPhoto,
                    'estimated_cost' => $estimatedCost,
                    'final_cost' => $finalCost,
                    'labour_cost' => (float) ($validated['labour_cost'] ?? 0),
                    'amount_paid' => 0,
                    'amount_due' => $costToUse,
                    'payment_due_date' => $validated['payment_due_date'] ?? null,
                    'repair_status' => 'received',
                    'customer_notes' => $validated['customer_notes'] ?? null,
                    'internal_notes' => $validated['internal_notes'] ?? null,
                    'created_by' => $user->id,
                ]);

                // Record advance / initial payment if provided
                $initialPayment = (float) ($validated['payment_amount'] ?? 0);
                if ($initialPayment > 0) {
                    $paymentAmount = min($initialPayment, $costToUse);
                    RepairPayment::create([
                        'shop_id' => $user->shop_id,
                        'repair_id' => $repair->id,
                        'amount' => $paymentAmount,
                        'payment_method' => $validated['payment_method'] ?? 'cash',
                        'payment_date' => $validated['payment_date'] ?? $validated['date_received'] ?? now(),
                        'notes' => $validated['payment_notes'] ?? 'Advance payment',
                        'created_by' => $user->id,
                    ]);

                    $repair->recalculatePaymentStatus();
                }

                if (!empty($validated['parts']) && is_array($validated['parts'])) {
                    foreach ($validated['parts'] as $partData) {
                        $invItemId = $partData['inventory_item_id'] ?? null;
                        $qty = (int) ($partData['quantity'] ?? 1);
                        if ($invItemId) {
                            $invItem = \App\Models\InventoryItem::forShop($user->shop_id)->lockForUpdate()->find($invItemId);
                            if (!$invItem) {
                                throw new \Exception("Inventory part ID {$invItemId} not found.");
                            }
                            if ($invItem->current_stock < $qty) {
                                throw new \Exception("Insufficient stock for part '{$invItem->name}'. Current stock: {$invItem->current_stock}, requested: {$qty}.");
                            }

                            $invItem->decrement('current_stock', $qty);

                            \App\Models\StockMovement::create([
                                'shop_id' => $user->shop_id,
                                'inventory_item_id' => $invItem->id,
                                'movement_type' => 'repair_usage',
                                'quantity' => -$qty,
                                'unit_cost' => $invItem->purchase_price,
                                'reference_type' => 'repair',
                                'reference_id' => $repair->id,
                                'notes' => "Used in Repair Job Card #{$repair->job_number}",
                            ]);
                        }

                        $repair->parts()->create([
                            'shop_id' => $user->shop_id,
                            'inventory_item_id' => $invItemId,
                            'part_name' => $partData['part_name'] ?? ($invItem->name ?? 'Part'),
                            'part_number' => $partData['part_number'] ?? null,
                            'cost_price' => $partData['cost_price'] ?? ($invItem->purchase_price ?? 0),
                            'selling_price' => $partData['selling_price'] ?? ($invItem->selling_price ?? 0),
                            'quantity' => $qty,
                        ]);
                    }
                }

                $repair->recalculatePaymentStatus();

                return $repair->load(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty']);
            });

            return response()->json([
                'success' => true,
                'message' => 'Repair job card created successfully.',
                'data' => new RepairResource($repair),
            ], 201);
        } catch (\Exception $e) {
            return response()->json([
                'success' => false,
                'message' => 'Failed to create repair job card: ' . $e->getMessage(),
            ], 500);
        }
    }

    /**
     * Display details of a specific repair.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)
            ->with(['customer', 'device', 'technician', 'parts', 'payments.creator', 'creator.staff', 'warranty'])
            ->find($id);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        return response()->json([
            'success' => true,
            'data' => new RepairResource($repair),
        ]);
    }

    /**
     * Update repair job card details.
     */
    public function update(UpdateRepairRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)->find($id);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        if ($repair->repair_status === 'delivered') {
            $user = $request->user();
            if ($user->role !== 'owner') {
                return response()->json([
                    'success' => false,
                    'message' => 'Job Card is Delivered & finalized. Only shop admin can change status.',
                ], 403);
            }

            if (empty($user->security_pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Please set up a 4-digit Security PIN in Settings before changing delivered status.',
                    'requires_pin_setup' => true,
                ], 422);
            }

            $pin = $request->input('security_pin');
            if (empty($pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Security PIN is required to change status of a delivered repair.',
                    'requires_pin' => true,
                ], 422);
            }

            if (!Hash::check($pin, $user->security_pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Invalid Security PIN.',
                ], 422);
            }
        }

        $validated = $request->validated();
        if (array_key_exists('technician_id', $validated) && !empty($validated['technician_id'])) {
            $tech = \App\Models\Technician::forShop($user->shop_id)->find($validated['technician_id']);
            if (!$tech || !$tech->is_active) {
                return response()->json([
                    'success' => false,
                    'message' => 'Selected technician is inactive or does not belong to your shop.',
                ], 422);
            }
        }

        if ($repair->repair_status === 'delivered') {
            // Front/back condition photos are locked after delivery, but customer handover photo can still be attached/updated
            unset($validated['device_photo'], $validated['device_photo_front'], $validated['device_photo_back']);
            if ($request->hasFile('customer_photo') || array_key_exists('customer_photo', $validated)) {
                $validated['customer_photo'] = $this->processPhoto($request, $validated['customer_photo'] ?? null, 'customer_photo', 'customer');
            }
        } else {
            if ($request->hasFile('device_photo') || array_key_exists('device_photo', $validated) || array_key_exists('device_photo_front', $validated)) {
                $validated['device_photo'] = $this->processPhoto($request, $validated['device_photo_front'] ?? $validated['device_photo'] ?? null, 'device_photo', 'front');
            }
            if ($request->hasFile('device_photo_back') || array_key_exists('device_photo_back', $validated)) {
                $validated['device_photo_back'] = $this->processPhoto($request, $validated['device_photo_back'] ?? null, 'device_photo_back', 'back');
            }
            if ($request->hasFile('customer_photo') || array_key_exists('customer_photo', $validated)) {
                $validated['customer_photo'] = $this->processPhoto($request, $validated['customer_photo'] ?? null, 'customer_photo', 'customer');
            }
        }

        $hasPaymentAmount = array_key_exists('payment_amount', $validated) && $validated['payment_amount'] !== null;
        $targetPaid = $hasPaymentAmount ? (float) $validated['payment_amount'] : null;
        $paymentMethod = $validated['payment_method'] ?? null;
        $hasPaymentNotes = array_key_exists('payment_notes', $validated);
        $paymentNotes = $hasPaymentNotes ? (trim((string) ($validated['payment_notes'] ?? '')) ?: null) : null;
        unset($validated['payment_amount'], $validated['payment_method'], $validated['payment_notes']);

        $repair->update($validated);

        if ($hasPaymentAmount && abs($targetPaid - (float) $repair->amount_paid) > 0.001) {
            $existingPayments = $repair->payments()->get();
            if ($existingPayments->count() === 1) {
                $firstPayment = $existingPayments->first();
                if ($targetPaid <= 0) {
                    $firstPayment->delete();
                } else {
                    $pmtUpdate = ['amount' => $targetPaid];
                    if ($paymentMethod) $pmtUpdate['payment_method'] = $paymentMethod;
                    if ($hasPaymentNotes) $pmtUpdate['notes'] = $paymentNotes;
                    $firstPayment->update($pmtUpdate);
                }
            } elseif ($existingPayments->count() > 1) {
                if ($targetPaid <= 0) {
                    $repair->payments()->delete();
                } else {
                    $remaining = $targetPaid;
                    foreach ($existingPayments as $pmt) {
                        if ($remaining <= 0) {
                            $pmt->delete();
                        } else {
                            $alloc = min((float) $pmt->amount, $remaining);
                            $pmt->update(['amount' => $alloc]);
                            $remaining -= $alloc;
                        }
                    }
                    if ($remaining > 0) {
                        $repair->payments()->create([
                            'shop_id' => $user->shop_id,
                            'amount' => $remaining,
                            'payment_method' => $paymentMethod ?? 'cash',
                            'payment_date' => now(),
                            'notes' => $paymentNotes,
                            'created_by' => $user->id,
                        ]);
                    }
                }
            } elseif ($targetPaid > 0) {
                $repair->payments()->create([
                    'shop_id' => $user->shop_id,
                    'amount' => $targetPaid,
                    'payment_method' => $paymentMethod ?? 'cash',
                    'payment_date' => now(),
                    'notes' => $paymentNotes,
                    'created_by' => $user->id,
                ]);
            }
        } elseif (($paymentMethod !== null || $hasPaymentNotes) && (float) $repair->amount_paid > 0) {
            $latestPayment = $repair->payments()->latest('id')->first();
            if ($latestPayment) {
                $pmtUpdate = [];
                if ($paymentMethod !== null) $pmtUpdate['payment_method'] = $paymentMethod;
                if ($hasPaymentNotes) $pmtUpdate['notes'] = $paymentNotes;
                if (!empty($pmtUpdate)) {
                    $latestPayment->update($pmtUpdate);
                }
            }
        }

        $repair->recalculatePaymentStatus();

        return response()->json([
            'success' => true,
            'message' => 'Repair job card updated successfully.',
            'data' => new RepairResource($repair->load(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty'])),
        ]);
    }

    /**
     * Update repair status.
     */
    public function updateStatus(UpdateRepairStatusRequest $request, int $id): JsonResponse
    {
        $user = $request->user();
        $repair = Repair::forShop($user->shop_id)->find($id);

        if (!$repair) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        if ($repair->repair_status === 'delivered') {
            $user = $request->user();
            if ($user->role !== 'owner') {
                return response()->json([
                    'success' => false,
                    'message' => 'Job Card is Delivered & finalized. Only shop admin can change status.',
                ], 403);
            }

            if (empty($user->security_pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Please set up a 4-digit Security PIN in Settings before changing delivered status.',
                    'requires_pin_setup' => true,
                ], 422);
            }

            $pin = $request->input('security_pin');
            if (empty($pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Security PIN is required to change status of a delivered repair.',
                    'requires_pin' => true,
                ], 422);
            }

            if (!Hash::check($pin, $user->security_pin)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Invalid Security PIN.',
                ], 422);
            }
        }

        $validated = $request->validated();
        $newStatus = $validated['repair_status'];

        $updateData = ['repair_status' => $newStatus];
        if ($newStatus === 'delivered' && !$repair->delivered_date) {
            $updateData['delivered_date'] = now();
        }

        if (!empty($validated['notes'])) {
            $updateData['internal_notes'] = ($repair->internal_notes ? $repair->internal_notes . "\n" : '') .
                "[" . now()->toDateTimeString() . " Status: $newStatus] " . $validated['notes'];
        }

        if ($request->hasFile('customer_photo') || array_key_exists('customer_photo', $validated) || $request->filled('customer_photo')) {
            $customerPhoto = $this->processPhoto($request, $validated['customer_photo'] ?? $request->input('customer_photo') ?? null, 'customer_photo', 'customer');
            if ($customerPhoto !== null) {
                $updateData['customer_photo'] = $customerPhoto;
            }
        }

        $repair->update($updateData);

        return response()->json([
            'success' => true,
            'message' => "Repair status updated to {$newStatus}.",
            'data' => new RepairResource($repair->load(['customer', 'device', 'technician', 'parts', 'payments', 'creator', 'warranty'])),
        ]);
    }

    private function resolveRepairId(mixed $repair): int
    {
        if ($repair instanceof Repair) {
            return (int) $repair->id;
        }
        return (int) $repair;
    }

    /**
     * Delete repair job card.
     */
    public function destroy(Request $request, mixed $repair): JsonResponse
    {
        $user = $request->user();
        if ($user->role !== 'owner') {
            return response()->json([
                'success' => false,
                'message' => 'Only the shop owner can delete repair jobs.',
            ], 403);
        }

        if (empty($user->security_pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Please set up a 4-digit Security PIN in Settings before deleting repairs.',
                'requires_pin_setup' => true,
            ], 422);
        }

        $pin = $request->input('security_pin');
        if (empty($pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Security PIN is required to delete repair job card.',
                'requires_pin' => true,
            ], 422);
        }

        if (!Hash::check($pin, $user->security_pin)) {
            return response()->json([
                'success' => false,
                'message' => 'Invalid Security PIN.',
            ], 422);
        }

        $id = $this->resolveRepairId($repair);
        $repairRecord = Repair::forShop($user->shop_id)->find($id);

        if (!$repairRecord) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        DB::transaction(function () use ($repairRecord) {
            $repairRecord->parts()->delete();
            $repairRecord->payments()->delete();
            $repairRecord->delete();
        });

        return response()->json([
            'success' => true,
            'message' => 'Repair job card deleted successfully.',
        ]);
    }

    /**
     * Process and store photo from file upload or base64 data URL.
     */
    private function processPhoto(Request $request, ?string $photo, string $field, string $prefix = 'repair'): ?string
    {
        if ($request->hasFile($field)) {
            $path = $request->file($field)->store('repairs/photos', 'public');
            return 'storage/' . $path;
        } elseif (!empty($photo) && str_starts_with($photo, 'data:image')) {
            try {
                $imageParts = explode(';base64,', $photo);
                if (count($imageParts) === 2) {
                    $imageTypeAux = explode('image/', $imageParts[0]);
                    $imageType = $imageTypeAux[1] ?? 'jpeg';
                    if (str_contains($imageType, '+')) {
                        $imageType = explode('+', $imageType)[0];
                    }
                    $imageBase64 = base64_decode($imageParts[1]);
                    $fileName = 'repairs/photos/' . $prefix . '_' . uniqid() . '.' . $imageType;
                    Storage::disk('public')->put($fileName, $imageBase64);
                    return 'storage/' . $fileName;
                }
            } catch (\Exception $e) {
                Log::warning("Repair {$field} save failed: " . $e->getMessage());
            }
        }
        if (empty($photo)) {
            return null;
        }
        return $photo;
    }

    private function processDevicePhoto(Request $request, ?string $devicePhoto): ?string
    {
        return $this->processPhoto($request, $devicePhoto, 'device_photo', 'repair');
    }

    /**
     * Update or reschedule the remaining payment due date for a repair.
     */
    public function updatePaymentDueDate(Request $request, mixed $repair): JsonResponse
    {
        $user = $request->user();
        $id = $this->resolveRepairId($repair);
        $repairRecord = Repair::forShop($user->shop_id)->find($id);

        if (!$repairRecord) {
            return response()->json([
                'success' => false,
                'message' => 'Repair job card not found or unauthorized.',
            ], 404);
        }

        $validated = $request->validate([
            'payment_due_date' => ['nullable', 'date'],
        ]);

        $repairRecord->payment_due_date = $repairRecord->amount_due > 0
            ? ($validated['payment_due_date'] ?: null)
            : null;
        $repairRecord->save();

        return response()->json([
            'success' => true,
            'message' => $repairRecord->payment_due_date
                ? 'Payment due date updated successfully.'
                : 'Payment due date cleared.',
            'data' => new RepairResource($repairRecord->fresh(['customer', 'device', 'technician', 'parts', 'payments.creator', 'creator', 'warranty'])),
        ]);
    }
}