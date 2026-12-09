<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (!Schema::hasColumn('used_mobiles', 'purchase_payment_note')) {
                $table->text('purchase_payment_note')->nullable()->after('payment_mode');
            }
        });
    }

    public function down(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (Schema::hasColumn('used_mobiles', 'purchase_payment_note')) {
                $table->dropColumn('purchase_payment_note');
            }
        });
    }
};
