<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('inventory_custom_options', function (Blueprint $table) {
            $table->id();
            $table->foreignId('shop_id')->constrained('shops')->cascadeOnDelete();
            $table->string('option_type', 50); // accessory_category, spare_part_category, mobile_brand, mobile_model
            $table->string('parent_key', 120)->nullable(); // e.g. lowercase brand name for mobile_model
            $table->string('value', 150);
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();

            $table->index(['shop_id', 'option_type']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('inventory_custom_options');
    }
};
