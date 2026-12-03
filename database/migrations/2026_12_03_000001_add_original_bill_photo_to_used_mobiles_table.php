<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('used_mobiles') && !Schema::hasColumn('used_mobiles', 'original_bill_photo')) {
            Schema::table('used_mobiles', function (Blueprint $table) {
                $table->string('original_bill_photo')->nullable()->after('id_proof_back_photo');
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('used_mobiles') && Schema::hasColumn('used_mobiles', 'original_bill_photo')) {
            Schema::table('used_mobiles', function (Blueprint $table) {
                $table->dropColumn('original_bill_photo');
            });
        }
    }
};
