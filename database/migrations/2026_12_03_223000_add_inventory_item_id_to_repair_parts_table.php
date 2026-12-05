<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('repair_parts', function (Blueprint $table) {
            if (!Schema::hasColumn('repair_parts', 'inventory_item_id')) {
                $table->unsignedBigInteger('inventory_item_id')->nullable()->after('repair_id')->index();
            }
        });
    }

    public function down(): void
    {
        Schema::table('repair_parts', function (Blueprint $table) {
            if (Schema::hasColumn('repair_parts', 'inventory_item_id')) {
                $table->dropColumn('inventory_item_id');
            }
        });
    }
};
