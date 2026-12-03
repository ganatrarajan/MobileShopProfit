<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (!Schema::hasColumn('used_mobiles', 'device_type')) {
                $table->string('device_type', 30)->default('mobile')->after('model');
            }
        });
    }

    public function down(): void
    {
        Schema::table('used_mobiles', function (Blueprint $table) {
            if (Schema::hasColumn('used_mobiles', 'device_type')) {
                $table->dropColumn('device_type');
            }
        });
    }
};
