<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('sales', function (Blueprint $table) {
            if (!Schema::hasColumn('sales', 'payment_due_date')) {
                $table->date('payment_due_date')->nullable()->after('payment_status')->index();
            }
        });

        Schema::table('repairs', function (Blueprint $table) {
            if (!Schema::hasColumn('repairs', 'payment_due_date')) {
                $table->date('payment_due_date')->nullable()->after('amount_due')->index();
            }
        });
    }

    public function down(): void
    {
        Schema::table('sales', function (Blueprint $table) {
            if (Schema::hasColumn('sales', 'payment_due_date')) {
                $table->dropIndex(['payment_due_date']);
                $table->dropColumn('payment_due_date');
            }
        });

        Schema::table('repairs', function (Blueprint $table) {
            if (Schema::hasColumn('repairs', 'payment_due_date')) {
                $table->dropIndex(['payment_due_date']);
                $table->dropColumn('payment_due_date');
            }
        });
    }
};
