<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

use Illuminate\Support\Facades\DB;

class Repair extends Model
{
    use SoftDeletes;
    use HasFactory;

    protected $fillable = [
        'shop_id',
        'customer_id',
        'device_id',
        'technician_id',
        'technician_earning',
        'technician_paid_amount',
        'job_number',
        'date_received',
        'expected_delivery_date',
        'expected_delivery_time',
        'delivered_date',
        'problem_description',
        'device_condition',
        'condition_notes',
        'accessories_received',
        'accessories_notes',
        'pin_passcode',
        'device_photo',
        'device_photo_back',
        'customer_photo',
        'estimated_cost',
        'final_cost',
        'labour_cost',
        'amount_paid',
        'amount_due',
        'payment_due_date',
        'repair_status',
        'customer_notes',
        'internal_notes',
        'created_by',
    ];

    protected $casts = [
        'date_received' => 'date',
        'expected_delivery_date' => 'date',
        'payment_due_date' => 'date',
        'delivered_date' => 'datetime',
        'device_condition' => 'array',
        'accessories_received' => 'array',
        'estimated_cost' => 'decimal:2',
        'final_cost' => 'decimal:2',
        'labour_cost' => 'decimal:2',
        'amount_paid' => 'decimal:2',
        'amount_due' => 'decimal:2',
        'technician_earning' => 'decimal:2',
        'technician_paid_amount' => 'decimal:2',
    ];

    protected $appends = [
        'technician_payable',
        'shop_share',
        'technician_payment_status',
        'effective_cost',
        'net_profit',
    ];

    /**
     * Resolve photo paths dynamically to current request origin (e.g. Wi-Fi IP, localhost, domain).
     */
    protected function formatPhotoUrl(?string $value): ?string
    {
        if (empty($value)) {
            return null;
        }

        if (str_starts_with($value, 'data:image')) {
            return $value;
        }

        if (preg_match('#(?:https?://[^/]+)?/?storage/(.+)#i', $value, $matches)) {
            $storagePath = 'storage/' . $matches[1];
            $origin = request() ? request()->getSchemeAndHttpHost() : config('app.url');
            return rtrim($origin, '/') . '/' . ltrim($storagePath, '/');
        } elseif (str_starts_with($value, 'repairs/photos/')) {
            $storagePath = 'storage/' . $value;
            $origin = request() ? request()->getSchemeAndHttpHost() : config('app.url');
            return rtrim($origin, '/') . '/' . ltrim($storagePath, '/');
        }

        return $value;
    }

    public function getDevicePhotoAttribute($value): ?string
    {
        return $this->formatPhotoUrl($value);
    }

    public function getDevicePhotoBackAttribute($value): ?string
    {
        return $this->formatPhotoUrl($value);
    }

    public function getCustomerPhotoAttribute($value): ?string
    {
        return $this->formatPhotoUrl($value);
    }

    public function scopeForShop($query, $shopId)
    {
        return $query->where('shop_id', $shopId);
    }

    public function shop(): BelongsTo
    {
        return $this->belongsTo(Shop::class);
    }

    public function customer(): BelongsTo
    {
        return $this->belongsTo(Customer::class)->withTrashed();
    }

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class)->withTrashed();
    }

    public function technician(): BelongsTo
    {
        return $this->belongsTo(Technician::class);
    }

    public function parts(): HasMany
    {
        return $this->hasMany(RepairPart::class);
    }

    public function payments(): HasMany
    {
        return $this->hasMany(RepairPayment::class);
    }

    public function technicianPayments(): HasMany
    {
        return $this->hasMany(TechnicianPayment::class);
    }

    public function creator(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by');
    }

    public function warranty(): \Illuminate\Database\Eloquent\Relations\HasOne
    {
        return $this->hasOne(Warranty::class)->whereNull('warranties.deleted_at')->latestOfMany();
    }

    public function warranties(): HasMany
    {
        return $this->hasMany(Warranty::class)->whereNull('warranties.deleted_at');
    }

    public function getEffectiveCostAttribute(): float
    {
        if ((float) $this->final_cost > 0) {
            return (float) $this->final_cost;
        }

        $partsSellingTotal = $this->relationLoaded('parts')
            ? (float) $this->parts->sum(fn($p) => (float) $p->selling_price * (int) $p->quantity)
            : (float) $this->parts()->sum(DB::raw('selling_price * quantity'));

        $calculatedCost = $partsSellingTotal + (float) $this->labour_cost;
        return max((float) $this->estimated_cost, $calculatedCost);
    }

    public function getNetProfitAttribute(): float
    {
        // Net profit is based strictly on actual amount received, excluding uncollected dues
        $received = (float) $this->amount_paid;
        $partsCostTotal = $this->relationLoaded('parts')
            ? (float) $this->parts->sum(fn($p) => (float) (($p->cost_price !== null && (float)$p->cost_price > 0) ? $p->cost_price : $p->selling_price) * (int) $p->quantity)
            : (float) $this->parts()->sum(DB::raw('COALESCE(NULLIF(cost_price, 0), selling_price) * quantity'));
        $earning = (float) $this->technician_earning;

        return max(0.0, round($received - $partsCostTotal - $earning, 2));
    }

    public function getExpectedNetProfitAttribute(): float
    {
        $effective = $this->effective_cost;
        $partsCostTotal = $this->relationLoaded('parts')
            ? (float) $this->parts->sum(fn($p) => (float) (($p->cost_price !== null && (float)$p->cost_price > 0) ? $p->cost_price : $p->selling_price) * (int) $p->quantity)
            : (float) $this->parts()->sum(DB::raw('COALESCE(NULLIF(cost_price, 0), selling_price) * quantity'));
        $earning = (float) $this->technician_earning;

        return max(0.0, round($effective - $partsCostTotal - $earning, 2));
    }

    public function getTechnicianPayableAttribute(): float
    {
        $earning = (float) $this->technician_earning;
        $paid = (float) $this->technician_paid_amount;
        return max(0.0, round($earning - $paid, 2));
    }

    public function getShopShareAttribute(): float
    {
        $totalCost = $this->effective_cost;
        $earning = (float) $this->technician_earning;
        return max(0.0, round($totalCost - $earning, 2));
    }

    public function getTechnicianPaymentStatusAttribute(): string
    {
        $earning = (float) $this->technician_earning;
        $paid = (float) $this->technician_paid_amount;

        if ($earning <= 0) {
            return 'unassigned';
        }
        if ($paid >= $earning) {
            return 'paid';
        }
        if ($paid > 0) {
            return 'partially_paid';
        }
        return 'unpaid';
    }

    public function recalculatePaymentStatus(): void
    {
        $totalPaid = (float) $this->payments()->sum('amount');
        $totalCost = $this->effective_cost;
        $due = max(0.0, round($totalCost - $totalPaid, 2));

        $directTechPaid = (float) $this->technicianPayments()->sum('amount');
        $techPaid = max((float) $this->technician_paid_amount, $directTechPaid);

        $updateData = [
            'amount_paid' => $totalPaid,
            'amount_due' => $due,
            'technician_paid_amount' => $techPaid,
        ];
        if ($due <= 0) {
            $updateData['payment_due_date'] = null;
        }
        $this->update($updateData);
    }

    protected static function booted(): void
    {
        static::deleting(function ($repair) {
            foreach ($repair->warranties()->get() as $warranty) {
                $warranty->delete();
            }
        });
    }
}