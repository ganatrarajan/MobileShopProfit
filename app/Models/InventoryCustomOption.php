<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class InventoryCustomOption extends Model
{
    use HasFactory;

    protected $fillable = [
        'shop_id',
        'option_type',
        'parent_key',
        'value',
        'created_by',
    ];

    public function shop(): BelongsTo
    {
        return $this->belongsTo(Shop::class);
    }
}
