<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class RepairResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $isOwner = $request->user()?->role === 'owner';

        return [
            'id' => $this->id,
            'shop_id' => $this->shop_id,
            'customer_id' => $this->customer_id,
            'device_id' => $this->device_id,
            'technician_id' => $this->technician_id,
            'technician_name' => $this->technician?->name,
            'technician_earning' => (float) $this->technician_earning,
            'technician_paid_amount' => (float) $this->technician_paid_amount,
            'technician_payable' => (float) $this->technician_payable,
            'shop_share' => $isOwner ? (float) $this->shop_share : 0.0,
            'effective_cost' => $isOwner ? (float) $this->effective_cost : 0.0,
            'net_profit' => $isOwner ? (float) $this->net_profit : 0.0,
            'expected_net_profit' => $isOwner ? (float) $this->expected_net_profit : 0.0,
            'technician_payment_status' => $this->technician_payment_status,
            'job_number' => $this->job_number,
            'date_received' => $this->date_received?->format('Y-m-d'),
            'expected_delivery_date' => $this->expected_delivery_date?->format('Y-m-d'),
            'expected_delivery_time' => $this->expected_delivery_time,
            'delivered_date' => $this->delivered_date?->toIso8601String(),
            'problem_description' => $this->problem_description,
            'device_condition' => $this->device_condition ?? [],
            'condition_notes' => $this->condition_notes,
            'accessories_received' => $this->accessories_received ?? [],
            'accessories_notes' => $this->accessories_notes,
            'pin_passcode' => $this->pin_passcode,
            'device_photo' => $this->device_photo,
            'device_photo_front' => $this->device_photo,
            'device_photo_back' => $this->device_photo_back,
            'customer_photo' => $this->customer_photo,
            'estimated_cost' => (float) $this->estimated_cost,
            'final_cost' => (float) $this->final_cost,
            'labour_cost' => (float) $this->labour_cost,
            'amount_paid' => (float) $this->amount_paid,
            'amount_due' => (float) $this->amount_due,
            'payment_due_date' => $this->payment_due_date?->format('Y-m-d'),
            'repair_status' => $this->repair_status,
            'customer_notes' => $this->customer_notes,
            'internal_notes' => $this->internal_notes,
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
            'technician' => $this->whenLoaded('technician', function () {
                return [
                    'id' => $this->technician->id,
                    'name' => $this->technician->name,
                    'mobile' => $this->technician->mobile,
                    'specialization' => $this->technician->specialization,
                    'is_active' => (bool) $this->technician->is_active,
                ];
            }),
            'parts' => RepairPartResource::collection($this->whenLoaded('parts')),
            'payments' => RepairPaymentResource::collection($this->whenLoaded('payments')),
            'warranty' => $this->whenLoaded('warranty', function () {
                return ($this->warranty && !$this->warranty->trashed()) ? new WarrantyResource($this->warranty) : null;
            }),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}