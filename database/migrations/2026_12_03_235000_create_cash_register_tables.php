<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('cash_register_sessions', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('shop_id')->index();
            $table->date('register_date');
            $table->string('status', 20)->default('open'); // open, closed
            $table->decimal('opening_cash', 12, 2)->default(0);
            $table->decimal('opening_online', 12, 2)->default(0);
            $table->decimal('expected_closing_cash', 12, 2)->nullable();
            $table->decimal('actual_closing_cash', 12, 2)->nullable();
            $table->decimal('cash_difference', 12, 2)->nullable();
            $table->json('denominations')->nullable();
            $table->text('closing_notes')->nullable();
            $table->unsignedBigInteger('opened_by')->nullable();
            $table->timestamp('opened_at')->nullable();
            $table->unsignedBigInteger('closed_by')->nullable();
            $table->timestamp('closed_at')->nullable();
            $table->timestamps();

            $table->unique(['shop_id', 'register_date']);
        });

        Schema::create('cash_transactions', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('shop_id')->index();
            $table->foreignId('session_id')->nullable()->constrained('cash_register_sessions')->nullOnDelete();
            $table->date('transaction_date')->index();
            $table->string('type', 30); // cash_in, cash_out, online_in, online_out, bank_deposit, cash_withdraw
            $table->string('mode', 20); // cash, online
            $table->string('direction', 10); // in, out
            $table->decimal('amount', 12, 2);
            $table->string('category', 100)->nullable();
            $table->string('notes', 500)->nullable();
            $table->unsignedBigInteger('created_by')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('cash_transactions');
        Schema::dropIfExists('cash_register_sessions');
    }
};
