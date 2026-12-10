<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class SaleResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $isOwner = $request->user()?->role === 'owner';

        return [
            'id' => $this->id,
            'shop_id' => $this->shop_id,
            'sale_type' => $this->sale_type ?? 'regular',
            'customer_name' => $this->customer_name,
            'customer_mobile' => $this->customer_mobile,
            'customer_id' => $this->customer_id,
            'device_id' => $this->device_id,
            'invoice_number' => $this->invoice_number,
            'sale_date' => $this->sale_date?->toIso8601String(),
            'subtotal' => (float) $this->subtotal,
            'discount' => (float) $this->discount,
            'total_discount' => (float) ($this->discount + ($this->items ? $this->items->sum('discount') : 0)),
            'tax_amount' => (float) $this->tax_amount,
            'tax_rate' => (float) ($this->tax_rate ?? 0),
            'tax_type' => $this->tax_type ?? 'exclusive',
            'is_inter_state' => (bool) $this->is_inter_state,
            'cgst_amount' => (float) ($this->cgst_amount ?? 0),
            'sgst_amount' => (float) ($this->sgst_amount ?? 0),
            'igst_amount' => (float) ($this->igst_amount ?? 0),
            'grand_total' => (float) $this->grand_total,
            'amount_paid' => (float) $this->amount_paid,
            'amount_due' => (float) $this->amount_due,
            'total_cost' => $isOwner ? round((float) $this->total_cost, 2) : 0.0,
            'net_profit' => $isOwner ? round((float) $this->net_profit, 2) : 0.0,
            'expected_net_profit' => $isOwner ? round((float) $this->expected_net_profit, 2) : 0.0,
            'profit_margin_percent' => $isOwner ? (float) $this->profit_margin_percent : 0.0,
            'payment_status' => $this->payment_status,
            'payment_due_date' => $this->payment_due_date?->format('Y-m-d'),
            'notes' => $this->notes,
            'created_by' => $this->created_by,
            'creator_name' => $this->creator?->name,
            'creator_role' => $this->creator ? ($this->creator->role === 'staff' ? 'staff' : 'admin') : null,
            'creator_signature_url' => ($this->creator && $this->creator->role === 'staff') ? $this->creator->staff?->signature_url : null,
            'customer' => $this->whenLoaded('customer', function () {
                return new CustomerResource($this->customer);
            }),
            'device' => $this->whenLoaded('device', function () {
                return new DeviceResource($this->device);
            }),
            'items' => SaleItemResource::collection($this->whenLoaded('items')),
            'payments' => SalePaymentResource::collection($this->whenLoaded('payments')),
            'warranty' => $this->whenLoaded('warranty', function () {
                return ($this->warranty && !$this->warranty->trashed()) ? new WarrantyResource($this->warranty) : null;
            }),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}