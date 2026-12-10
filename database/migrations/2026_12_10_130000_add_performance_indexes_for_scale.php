<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Composite & single indexes for multi-tenant (shop_id) queries at 1k–10k+ scale.
     */
    private array $indexes = [
        // Sales (Dashboard, Sales list, Due reminders, Cash Register)
        ['sales', ['shop_id', 'sale_date'], 'idx_sales_shop_date'],
        ['sales', ['shop_id', 'payment_status'], 'idx_sales_shop_pay_status'],
        ['sales', ['shop_id', 'amount_due', 'payment_due_date'], 'idx_sales_shop_due_rem'],

        // Repairs (Dashboard, Job list, Due reminders, Technician workload)
        ['repairs', ['shop_id', 'date_received'], 'idx_repairs_shop_date'],
        ['repairs', ['shop_id', 'repair_status'], 'idx_repairs_shop_status'],
        ['repairs', ['shop_id', 'amount_due', 'payment_due_date'], 'idx_repairs_shop_due_rem'],
        ['repairs', ['shop_id', 'technician_id', 'repair_status'], 'idx_repairs_shop_tech_status'],

        // Used Mobiles (Dashboard, Stock/Sold tabs, Profit Ledger)
        ['used_mobiles', ['shop_id', 'status', 'sale_date'], 'idx_um_shop_status_sale_date'],
        ['used_mobiles', ['shop_id', 'purchase_date'], 'idx_um_shop_purchase_date'],
        ['used_mobiles', ['shop_id', 'amount_due'], 'idx_um_shop_due'],

        // Purchases & Expenses
        ['purchases', ['shop_id', 'purchase_date'], 'idx_purchases_shop_date'],
        ['purchases', ['shop_id', 'payment_status'], 'idx_purchases_shop_pay_status'],
        ['expenses', ['shop_id', 'expense_date'], 'idx_expenses_shop_date'],
        ['expenses', ['shop_id', 'category_id'], 'idx_expenses_shop_cat'],

        // Payment & Cash Register tables (Daily summary & date-range queries)
        ['sale_payments', ['shop_id', 'payment_date'], 'idx_sale_pmt_shop_date'],
        ['repair_payments', ['shop_id', 'payment_date'], 'idx_repair_pmt_shop_date'],
        ['used_mobile_payments', ['shop_id', 'payment_date'], 'idx_um_pmt_shop_date'],
        ['purchase_payments', ['shop_id', 'payment_date'], 'idx_purchase_pmt_shop_date'],
        ['cash_transactions', ['shop_id', 'transaction_date'], 'idx_cash_tx_shop_date'],

        // Inventory, Customers, Devices
        ['inventory_items', ['shop_id', 'category'], 'idx_inv_shop_category'],
        ['inventory_items', ['shop_id', 'current_stock'], 'idx_inv_shop_stock'],
        ['customers', ['shop_id', 'mobile'], 'idx_cust_shop_mobile'],
        ['devices', ['shop_id', 'imei_1'], 'idx_dev_shop_imei1'],

        // Warranties, Subscriptions, Notifications
        ['warranties', ['shop_id', 'status', 'warranty_end_date'], 'idx_war_shop_status_end'],
        ['subscriptions', ['shop_id', 'status', 'expiry_date'], 'idx_sub_shop_status_exp'],
        ['user_notifications', ['user_id', 'is_read'], 'idx_unotif_user_read'],
    ];

    public function up(): void
    {
        foreach ($this->indexes as [$table, $columns, $indexName]) {
            $this->addIndexIfMissing($table, $columns, $indexName);
        }
    }

    public function down(): void
    {
        foreach ($this->indexes as [$table, $columns, $indexName]) {
            $this->dropIndexIfExists($table, $indexName);
        }
    }

    private function addIndexIfMissing(string $table, array $columns, string $indexName): void
    {
        if (!Schema::hasTable($table)) {
            return;
        }

        foreach ($columns as $col) {
            if (!Schema::hasColumn($table, $col)) {
                return;
            }
        }

        $rows = DB::select("SHOW INDEX FROM `{$table}`");
        $existingByKey = [];
        foreach ($rows as $row) {
            if ($row->Key_name === $indexName) {
                return;
            }
            $existingByKey[$row->Key_name][(int) $row->Seq_in_index] = $row->Column_name;
        }

        $targetCols = implode(',', $columns);
        foreach ($existingByKey as $cols) {
            ksort($cols);
            if (implode(',', $cols) === $targetCols) {
                return;
            }
        }

        Schema::table($table, function (Blueprint $blueprint) use ($columns, $indexName) {
            $blueprint->index($columns, $indexName);
        });
    }

    private function dropIndexIfExists(string $table, string $indexName): void
    {
        if (!Schema::hasTable($table)) {
            return;
        }

        $exists = DB::select("SHOW INDEX FROM `{$table}` WHERE Key_name = ?", [$indexName]);
        if (empty($exists)) {
            return;
        }

        Schema::table($table, function (Blueprint $blueprint) use ($indexName) {
            $blueprint->dropIndex($indexName);
        });
    }
};
