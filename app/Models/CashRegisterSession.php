<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class CashRegisterSession extends Model
{
    use HasFactory;

    protected $fillable = [
        'shop_id',
        'register_date',
        'status',
        'opening_cash',
        'opening_online',
        'expected_closing_cash',
        'actual_closing_cash',
        'cash_difference',
        'denominations',
        'closing_notes',
        'opened_by',
        'opened_at',
        'closed_by',
        'closed_at',
    ];

    protected $casts = [
        'register_date' => 'date:Y-m-d',
        'opening_cash' => 'decimal:2',
        'opening_online' => 'decimal:2',
        'expected_closing_cash' => 'decimal:2',
        'actual_closing_cash' => 'decimal:2',
        'cash_difference' => 'decimal:2',
        'denominations' => 'array',
        'opened_at' => 'datetime',
        'closed_at' => 'datetime',
    ];

    public function scopeForShop($query, $shopId)
    {
        return $query->where('shop_id', $shopId);
    }

    public function transactions(): HasMany
    {
        return $this->hasMany(CashTransaction::class, 'session_id');
    }
}
