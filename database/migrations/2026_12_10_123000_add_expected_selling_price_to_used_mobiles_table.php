<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (!Schema::hasColumn('used_mobiles', 'expected_selling_price')) {
                $table->decimal('expected_selling_price', 12, 2)->nullable()->after('purchase_price');
            }
        });
    }

    public function down(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (Schema::hasColumn('used_mobiles', 'expected_selling_price')) {
                $table->dropColumn('expected_selling_price');
            }
        });
    }
};
