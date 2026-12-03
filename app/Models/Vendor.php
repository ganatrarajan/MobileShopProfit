<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Vendor extends Model
{
    use HasFactory, SoftDeletes;

    protected $fillable = [
        'shop_id',
        'name',
        'phone',
        'email',
        'address',
        'gst_number',
        'notes',
        'opening_balance',
    ];

    protected $casts = [
        'opening_balance' => 'decimal:2',
    ];

    public function scopeForShop($query, $shopId)
    {
        return $query->where('shop_id', $shopId);
    }

    public function shop(): BelongsTo
    {
        return $this->belongsTo(Shop::class);
    }

    public function purchases(): HasMany
    {
        return $this->hasMany(Purchase::class)->latest();
    }

    public function payments(): HasMany
    {
        return $this->hasMany(PurchasePayment::class)->latest();
    }

    public function balanceAdjustments(): HasMany
    {
        return $this->hasMany(VendorBalanceAdjustment::class)->latest('id');
    }

    public function getTotalPurchaseAttribute(): float
    {
        return (float) $this->purchases()->sum('grand_total');
    }

    public function getTotalPaidAttribute(): float
    {
        $purchasePaid = (float) $this->purchases()->sum('amount_paid');
        $standalonePaid = (float) $this->payments()->whereNull('purchase_id')->sum('amount');
        return $purchasePaid + $standalonePaid;
    }

    public function getOutstandingAmountAttribute(): float
    {
        return round((float) ($this->opening_balance ?? 0) + $this->total_purchase - $this->total_paid, 2);
    }
}
