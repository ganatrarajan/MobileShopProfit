<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('staff') && !Schema::hasColumn('staff', 'signature_path')) {
            Schema::table('staff', function (Blueprint $table) {
                $table->string('signature_path')->nullable()->after('notes');
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('staff') && Schema::hasColumn('staff', 'signature_path')) {
            Schema::table('staff', function (Blueprint $table) {
                $table->dropColumn('signature_path');
            });
        }
    }
};
