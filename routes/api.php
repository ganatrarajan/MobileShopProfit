<?php

use App\Http\Controllers\Api\V1\Admin\AdminNotificationController;
use App\Http\Controllers\Api\V1\Admin\AdminAuditLogController;
use App\Http\Controllers\Api\V1\Admin\AdminAuthController;
use App\Http\Controllers\Api\V1\Admin\AdminCustomerController;
use App\Http\Controllers\Api\V1\Admin\AdminDashboardController;
use App\Http\Controllers\Api\V1\Admin\AdminExpenseController;
use App\Http\Controllers\Api\V1\Admin\AdminInventoryController;
use App\Http\Controllers\Api\V1\Admin\AdminPageController;
use App\Http\Controllers\Api\V1\Admin\AdminPaymentController;
use App\Http\Controllers\Api\V1\Admin\AdminPaymentGatewayController;
use App\Http\Controllers\Api\V1\Admin\AdminPlanController;
use App\Http\Controllers\Api\V1\Admin\AdminRepairController;
use App\Http\Controllers\Api\V1\Admin\AdminReportController;
use App\Http\Controllers\Api\V1\Admin\AdminRevenueController;
use App\Http\Controllers\Api\V1\Admin\AdminSaleController;
use App\Http\Controllers\Api\V1\Admin\AdminShopController;
use App\Http\Controllers\Api\V1\Admin\AdminSubscriptionController;
use App\Http\Controllers\Api\V1\Admin\AdminSupportController;
use App\Http\Controllers\Api\V1\Admin\AdminTechnicianController;
use App\Http\Controllers\Api\V1\Admin\AdminUsedMobileController;
use App\Http\Controllers\Api\V1\Admin\AdminUserController;
use App\Http\Controllers\Api\V1\Admin\AdminWarrantyController;
use App\Http\Controllers\Api\V1\PublicPageApiController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\CustomerController;
use App\Http\Controllers\Api\V1\DashboardController;
use App\Http\Controllers\Api\V1\DeviceController;
use App\Http\Controllers\Api\V1\ExpenseCategoryController;
use App\Http\Controllers\Api\V1\ExpenseController;
use App\Http\Controllers\Api\V1\InventoryItemController;
use App\Http\Controllers\Api\V1\ProfitIntelligenceController;
use App\Http\Controllers\Api\V1\ProfitLedgerController;
use App\Http\Controllers\Api\V1\RepairController;
use App\Http\Controllers\Api\V1\RepairPartController;
use App\Http\Controllers\Api\V1\RepairPaymentController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\SaleController;
use App\Http\Controllers\Api\V1\SalePaymentController;
use App\Http\Controllers\Api\V1\ShopController;
use App\Http\Controllers\Api\V1\SubscriptionController;
use App\Http\Controllers\Api\V1\StaffController;
use App\Http\Controllers\Api\V1\TechnicianController;
use App\Http\Controllers\Api\V1\TechnicianPaymentController;
use App\Http\Controllers\Api\V1\SecurityPinController;
use App\Http\Controllers\Api\V1\UsedMobileController;
use App\Http\Controllers\Api\V1\WarrantyClaimController;
use App\Http\Controllers\Api\V1\WarrantyController;
use App\Http\Controllers\Api\V1\Admin\AdminVendorController;
use App\Http\Controllers\Api\V1\Admin\AdminPurchaseController;
use App\Http\Controllers\Api\V1\Admin\AdminReferralController;
use App\Http\Controllers\Api\V1\ReferralController;
use App\Http\Controllers\Api\V1\VendorController;
use App\Http\Controllers\Api\V1\PurchaseController;
use App\Http\Controllers\Api\V1\PurchasePaymentController;
use App\Http\Controllers\Api\V1\CashRegisterController;
use App\Http\Controllers\Api\V1\WebhookController;
use App\Http\Middleware\EnsureUserIsAdmin;
use App\Http\Middleware\EnsureShopIsActive;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Routes - Mobile Profits SaaS Platform
|--------------------------------------------------------------------------
*/

Route::prefix('v1')->group(function () {

    // Health check endpoint
    Route::get('/health', function () {
        return response()->json([
            'success'   => true,
            'message'   => 'Mobile Shop Profit API V1 Operational',
            'timestamp' => now()->toIso8601String(),
        ]);
    });

    // Public Content & Legal Pages APIs (Unauthenticated)
    Route::get('/public/pages', [PublicPageApiController::class, 'index']);
    Route::get('/public/pages/{slug}', [PublicPageApiController::class, 'getPage']);
    Route::get('/public/settings', [PublicPageApiController::class, 'getSettings']);
    Route::get('/public/app-version', [PublicPageApiController::class, 'getAppVersion']);
    Route::post('/public/delete-account-request', [PublicPageApiController::class, 'requestAccountDeletion']);

    // Public Razorpay Webhook Callback Endpoint
    Route::post('/webhooks/razorpay', [WebhookController::class, 'handleRazorpay']);

    // Admin Auth Public Route (Rate Limited)
    Route::post('/admin/auth/login', [AdminAuthController::class, 'login'])->middleware('throttle:10,1');

    // Admin Protected Routes (Sanctum Auth + Admin Role Middleware)
    Route::prefix('admin')->middleware(['auth:sanctum', EnsureUserIsAdmin::class])->group(function () {
        // Admin Profile & Credentials
        Route::get('/auth/me', [AdminAuthController::class, 'me']);
        Route::post('/auth/change-password', [AdminAuthController::class, 'changePassword']);
        Route::post('/auth/logout', [AdminAuthController::class, 'logout']);

        // Admin Dashboard Overview
        Route::get('/dashboard', [AdminDashboardController::class, 'index']);
        Route::get('/dashboard/app-opens-today', [AdminDashboardController::class, 'appOpensTodayUsers']);
        Route::get('/dashboard/web-logins-today', [AdminDashboardController::class, 'webLoginsTodayUsers']);

        // Admin Shop Management
        Route::get('/shops', [AdminShopController::class, 'index']);
        Route::get('/shops/{id}', [AdminShopController::class, 'show']);
        Route::get('/shops/{id}/tab/{tab}', [AdminShopController::class, 'tabData']);
        Route::post('/shops/{id}/toggle-status', [AdminShopController::class, 'toggleStatus']);
        Route::post('/shops/{id}/staff-limit', [AdminShopController::class, 'updateStaffLimit']);
        Route::post('/shops/{id}/web-access', [AdminShopController::class, 'updateWebAccess']);

        Route::post('/shops/{id}/staff', [AdminShopController::class, 'addStaff']);
        Route::put('/shops/{id}/staff/{staffId}', [AdminShopController::class, 'updateStaff']);
        Route::delete('/shops/{id}/staff/{staffId}', [AdminShopController::class, 'deleteStaff']);
        Route::post('/shops/{id}/staff/{staffId}/toggle-status', [AdminShopController::class, 'toggleStaffStatus']);
        Route::post('/shops/{id}/custom-pricing', [AdminShopController::class, 'updateCustomPricing']);
        Route::post('/shops/bulk-custom-pricing', [AdminShopController::class, 'applyBulkDiscount']);
        Route::post('/shops/bulk-clear-pricing', [AdminShopController::class, 'clearBulkDiscount']);

        // Admin User Management
        Route::get('/users', [AdminUserController::class, 'index']);
        Route::get('/users/{id}', [AdminUserController::class, 'show']);

        // Admin Subscription & Plans Management
        Route::get('/subscriptions', [AdminSubscriptionController::class, 'index']);
        Route::put('/subscriptions/{id}/status', [AdminSubscriptionController::class, 'updateStatus']);

        Route::get('/plans', [AdminPlanController::class, 'index']);
        Route::post('/plans', [AdminPlanController::class, 'store']);
        Route::put('/plans/{id}', [AdminPlanController::class, 'update']);
        Route::post('/plans/{id}/toggle-status', [AdminPlanController::class, 'toggleStatus']);
        Route::get('/settings/staff-addon-rate', [AdminPlanController::class, 'getStaffAddonRate']);
        Route::post('/settings/staff-addon-rate', [AdminPlanController::class, 'updateStaffAddonRate']);

        // Admin Payment Gateway Settings & Connection Test
        Route::get('/settings/payment-gateway', [AdminPaymentGatewayController::class, 'getSettings']);
        Route::post('/settings/payment-gateway', [AdminPaymentGatewayController::class, 'saveSettings']);
        Route::post('/settings/payment-gateway/test', [AdminPaymentGatewayController::class, 'testConnection']);

        // Admin Real Payments Log
        Route::get('/payments', [AdminPaymentController::class, 'index']);

        // Admin Revenue Analytics
        Route::get('/revenue', [AdminRevenueController::class, 'index']);

        // Admin Support Tickets & Problem Reports
        Route::get('/support', [AdminSupportController::class, 'index']);
        Route::put('/support/{id}/status', [AdminSupportController::class, 'updateStatus']);
        Route::get('/support/contact-info', [AdminSupportController::class, 'getContactInfo']);
        Route::post('/support/contact-info', [AdminSupportController::class, 'saveContactInfo']);

        // Admin Dynamic Pages & CMS Management
        Route::get('/pages', [AdminPageController::class, 'index']);
        Route::get('/pages/{slug}', [AdminPageController::class, 'show']);
        Route::put('/pages/{slug}', [AdminPageController::class, 'update']);
        Route::get('/system-settings', [AdminPageController::class, 'getSettings']);
        Route::post('/system-settings', [AdminPageController::class, 'saveSettings']);
        Route::get('/app-version', [AdminPageController::class, 'getAppVersion']);
        Route::post('/app-version', [AdminPageController::class, 'saveAppVersion']);
        Route::get('/otp-settings', [AdminPageController::class, 'getOtpSettings']);
        Route::post('/otp-settings', [AdminPageController::class, 'saveOtpSettings']);

        // Admin Audit Action Logs
        Route::get('/audit-logs', [AdminAuditLogController::class, 'index']);

        // Admin Global Data Views & Operations
        Route::get('/customers', [AdminCustomerController::class, 'index']);
        Route::get('/customers/{id}', [AdminCustomerController::class, 'show']);
        Route::get('/sales', [AdminSaleController::class, 'index']);
        Route::get('/sales/{id}', [AdminSaleController::class, 'show']);
        Route::get('/repairs', [AdminRepairController::class, 'index']);
        Route::get('/repairs/{id}', [AdminRepairController::class, 'show']);
        Route::get('/inventory', [AdminInventoryController::class, 'index']);
        Route::get('/inventory/{id}', [AdminInventoryController::class, 'show']);
        Route::get('/expenses', [AdminExpenseController::class, 'index']);
        Route::get('/warranties', [AdminWarrantyController::class, 'index']);
        Route::get('/technicians', [AdminTechnicianController::class, 'index']);
        Route::get('/vendors', [AdminVendorController::class, 'index']);
        Route::get('/purchases', [AdminPurchaseController::class, 'index']);
        Route::get('/purchases/{id}', [AdminPurchaseController::class, 'show']);

        // Admin Used Mobiles Management & Feature Adoption
        Route::get('/used-mobiles', [AdminUsedMobileController::class, 'index']);
        Route::get('/used-mobiles/users', [AdminUsedMobileController::class, 'usersUsage']);
        Route::get('/used-mobiles/{id}', [AdminUsedMobileController::class, 'show']);

                // Admin Push Notifications Broadcast Management
        Route::get('/notifications', [AdminNotificationController::class, 'index']);
        Route::get('/notifications/users', [AdminNotificationController::class, 'getUsers']);
        Route::post('/notifications/send', [AdminNotificationController::class, 'send']);
        Route::delete('/notifications/{id}', [AdminNotificationController::class, 'destroy']);

        // Admin Platform Business Intelligence Reports
        Route::get('/reports/summary', [AdminReportController::class, 'summary']);

        // Admin Dynamic Referral System Management
        Route::get('/referrals/overview', [AdminReferralController::class, 'overview']);
        Route::get('/referrals/settings', [AdminReferralController::class, 'getSettings']);
        Route::put('/referrals/settings', [AdminReferralController::class, 'updateSettings']);
        Route::get('/shops/{id}/referral-settings', [AdminReferralController::class, 'getShopReferralSettings']);
        Route::put('/shops/{id}/referral-settings', [AdminReferralController::class, 'updateShopReferralSettings']);
        Route::post('/shops/{id}/referral-points', [AdminReferralController::class, 'adjustShopPoints']);
    });

    // Public Referral Code Validation (for Register screen)
    Route::post('/referrals/validate', [ReferralController::class, 'validateCode'])->middleware('throttle:20,1');

    // Authentication Routes (Public & Rate Limited)
    Route::post('/auth/register', [AuthController::class, 'register'])->middleware('throttle:10,1');
    Route::post('/auth/register/send-otp', [AuthController::class, 'sendRegisterOtp'])->middleware('throttle:10,1');
    Route::post('/auth/register/verify-otp', [AuthController::class, 'verifyRegisterOtp'])->middleware('throttle:10,1');
    Route::post('/auth/register/resend-otp', [AuthController::class, 'resendRegisterOtp'])->middleware('throttle:10,1');
    Route::post('/auth/login', [AuthController::class, 'login'])->middleware('throttle:10,1');
    Route::post('/auth/forgot-password', [AuthController::class, 'forgotPassword'])->middleware('throttle:10,1');
    Route::post('/auth/forgot-password/send-otp', [AuthController::class, 'sendForgotPasswordOtp'])->middleware('throttle:10,1');
    Route::post('/auth/forgot-password/verify-otp', [AuthController::class, 'verifyForgotPasswordOtp'])->middleware('throttle:10,1');
    Route::post('/auth/forgot-password/reset-with-otp', [AuthController::class, 'resetPasswordWithOtp'])->middleware('throttle:10,1');
    Route::post('/auth/reset-password', [AuthController::class, 'resetPassword'])->middleware('throttle:10,1');

    // Protected Shop Owner Routes (Sanctum Auth)
    Route::middleware(['auth:sanctum', EnsureShopIsActive::class])->group(function () {
        // Dashboard Endpoint
        Route::get('/dashboard', [DashboardController::class, 'index']);
        Route::get('/staff-dashboard', [DashboardController::class, 'staffDashboard']);
        Route::get('/profit-ledger', [ProfitLedgerController::class, 'index']);

        // Auth User Profile & Password Change
        Route::get('/auth/me', [AuthController::class, 'me']);
        Route::get('/auth/session-check', [AuthController::class, 'sessionCheck']);
        Route::post('/auth/update-profile', [AuthController::class, 'updateProfile']);
        Route::post('/auth/profile/send-otp', [AuthController::class, 'sendProfileUpdateOtp'])->middleware('throttle:10,1');
        Route::post('/auth/profile/verify-otp', [AuthController::class, 'verifyProfileUpdateOtp'])->middleware('throttle:10,1');
        Route::post('/auth/change-password', [AuthController::class, 'changePassword']);
        Route::post('/auth/logout', [AuthController::class, 'logout']);
        Route::post('/auth/ping-open', [AuthController::class, 'pingAppOpen']);

        // Security PIN Management (Owner Only)
        Route::get('/security-pin/status', [SecurityPinController::class, 'status']);
        Route::post('/security-pin/setup', [SecurityPinController::class, 'setup']);
        Route::post('/security-pin/update', [SecurityPinController::class, 'update']);
        Route::post('/security-pin/forgot', [SecurityPinController::class, 'forgot']);
        Route::post('/security-pin/verify', [SecurityPinController::class, 'verify']);

        // Subscription & Payments (Shop Owner - Rate Limited)
        Route::get('/subscription/status', [SubscriptionController::class, 'status']);
        Route::post('/subscription/create-order', [SubscriptionController::class, 'createOrder'])->middleware('throttle:15,1');
        Route::post('/subscription/create-staff-addon-order', [SubscriptionController::class, 'createStaffAddonOrder'])->middleware('throttle:15,1');
        Route::post('/subscription/verify-payment', [SubscriptionController::class, 'verifyPayment'])->middleware('throttle:15,1');
        Route::post('/subscription/purchase-staff-addon', [SubscriptionController::class, 'purchaseStaffAddon'])->middleware('throttle:15,1');
        Route::get('/subscription/history', [SubscriptionController::class, 'history']);
        Route::get('/plans', [AdminPlanController::class, 'index']);

        // Refer & Earn (Dynamic per-shop config, wallet & passbook)
        Route::get('/referrals/summary', [ReferralController::class, 'summary']);
        Route::get('/referrals/shops/{shopId}/payments', [ReferralController::class, 'referredShopPayments']);

        // Support Requests (App Submissions)
        Route::get('/support/contact-info', [AdminSupportController::class, 'getContactInfo']);
        Route::post('/support-requests', [AdminSupportController::class, 'store']);

                // App User Inbox Notifications
        Route::get('/notifications', [AdminNotificationController::class, 'userNotifications']);
        Route::post('/notifications/read-all', [AdminNotificationController::class, 'markAllAsRead']);
        Route::post('/notifications/{id}/read', [AdminNotificationController::class, 'markAsRead']);
        Route::post('/fcm-token', [AdminNotificationController::class, 'updateFcmToken']);

        // Profit Intelligence USP module routes
        Route::get('/profit-intelligence', [ProfitIntelligenceController::class, 'index']);
        Route::get('/profit-intelligence/summary', [ProfitIntelligenceController::class, 'index']);
        Route::get('/profit-intelligence/details/{category}', [ProfitIntelligenceController::class, 'details']);

        // Shop Settings
        Route::get('/shop', [ShopController::class, 'show']);
        Route::post('/shop', [ShopController::class, 'store']);
        Route::put('/shop', [ShopController::class, 'update']);
        Route::post('/shop/logo', [ShopController::class, 'uploadLogo']);
        Route::post('/shop/signature', [ShopController::class, 'uploadSignature']);

        // Customers Module
        Route::get('/customers/sample-import', [CustomerController::class, 'sampleImport']);
        Route::post('/customers/import-preview', [CustomerController::class, 'importPreview']);
        Route::post('/customers/import', [CustomerController::class, 'import']);
        Route::apiResource('customers', CustomerController::class);

        // Customer Devices Module
        Route::get('/devices', [DeviceController::class, 'indexGlobal']);
        Route::get('/devices/search', [DeviceController::class, 'search']);
        Route::get('/device-brands', [DeviceController::class, 'getBrands']);
        Route::get('/device-models', [DeviceController::class, 'getModels']);
        Route::apiResource('customers.devices', DeviceController::class)->shallow();

        // Sales & Invoicing Module
        Route::apiResource('sales', SaleController::class);
        Route::post('/sales/{sale}/payments', [SalePaymentController::class, 'store']);
        Route::put('/sales/{sale}/payments/{payment}', [SalePaymentController::class, 'updateNote']);
        Route::put('/sales/{sale}/payment-due-date', [SaleController::class, 'updatePaymentDueDate']);

        // Repairs Module
        Route::apiResource('repairs', RepairController::class);
        Route::match(['post', 'patch', 'put'], '/repairs/{repair}/status', [RepairController::class, 'updateStatus']);
        Route::post('/repairs/{repair}/parts', [RepairPartController::class, 'store']);
        Route::match(['put', 'patch'], '/repair-parts/{part}', [RepairPartController::class, 'update']);
        Route::delete('/repairs/{repair}/parts/{part}', [RepairPartController::class, 'destroy']);
        Route::match(['post', 'delete'], '/repair-parts/{part}', [RepairPartController::class, 'destroy']);
        Route::post('/repairs/{repair}/payments', [RepairPaymentController::class, 'store']);
        Route::put('/repairs/{repair}/payments/{payment}', [RepairPaymentController::class, 'updateNote']);
        Route::put('/repairs/{repair}/payment-due-date', [RepairController::class, 'updatePaymentDueDate']);

        // Warranties Module
        Route::apiResource('warranties', WarrantyController::class);
        Route::match(['delete', 'post'], '/warranties/{warranty}/delete', [WarrantyController::class, 'destroy']);
        Route::match(['delete', 'post'], '/warranties/{warranty}', [WarrantyController::class, 'destroy']);
        Route::get('/warranties/{warranty}/claims', [WarrantyClaimController::class, 'index']);
        Route::post('/warranties/{warranty}/claims', [WarrantyClaimController::class, 'store']);
        Route::apiResource('warranty-claims', WarrantyClaimController::class);

        // Inventory Module
        Route::get('/inventory/check-imei', [InventoryItemController::class, 'checkImei']);
        Route::get('/inventory/custom-options', [InventoryItemController::class, 'getCustomOptions']);
        Route::post('/inventory/custom-options', [InventoryItemController::class, 'storeCustomOption']);
        Route::post('/inventory/{id}/stock', [InventoryItemController::class, 'addStock']);
        Route::post('/inventory/{id}/adjustment', [InventoryItemController::class, 'adjustStock']);
        Route::get('/inventory/{id}/movements', [InventoryItemController::class, 'movements']);
        Route::apiResource('inventory', InventoryItemController::class);

        // Purchase & Vendor Module
        Route::apiResource('vendors', VendorController::class);
        Route::post('/vendors/{vendor}/payments', [PurchasePaymentController::class, 'storeForVendor']);
        Route::post('/vendors/{vendor}/adjust-balance', [VendorController::class, 'adjustBalance']);
        Route::post('/purchases/{purchase}/add-stock', [PurchaseController::class, 'addStock']);
        Route::post('/purchases/{purchase}/remove-stock', [PurchaseController::class, 'removeStock']);
        Route::post('/purchases/{purchase}/payments', [PurchasePaymentController::class, 'store']);
        Route::apiResource('purchases', PurchaseController::class);

        // Used Mobiles Module (Second-hand Buy & Sell)
        Route::get('/used-mobiles/stats', [UsedMobileController::class, 'stats']);
        Route::post('/used-mobiles/{id}/repair-expense', [UsedMobileController::class, 'addRepairExpense']);
        Route::post('/used-mobiles/{id}/sell', [UsedMobileController::class, 'sell']);
        Route::delete('/used-mobiles/{id}/sale', [UsedMobileController::class, 'deleteSale']);
        Route::post('/used-mobiles/{id}/warranty', [UsedMobileController::class, 'addWarranty']);
        Route::post('/used-mobiles/{id}/payments', [UsedMobileController::class, 'addPayment']);
        Route::put('/used-mobiles/{id}/payments/{paymentId}', [UsedMobileController::class, 'updatePaymentNote']);
        Route::apiResource('used-mobiles', UsedMobileController::class);

        // Expense Management
        Route::apiResource('expense-categories', ExpenseCategoryController::class);
        Route::apiResource('expenses', ExpenseController::class);

        // Technicians Module
        Route::get('/technician/my-work-summary', [TechnicianController::class, 'getMyWorkSummary']);
        Route::apiResource('technicians', TechnicianController::class);
        Route::get('/technicians/{technician}/payments', [TechnicianPaymentController::class, 'index']);
        Route::post('/technicians/{technician}/payments', [TechnicianPaymentController::class, 'store']);
        Route::post('/technician-payments', [TechnicianPaymentController::class, 'store']);
        Route::delete('/technician-payments/{payment}', [TechnicianPaymentController::class, 'destroy']);
        Route::delete('/technicians/{technician}/payments/{payment}', [TechnicianPaymentController::class, 'destroy']);

        // Staff Module
        Route::post('/staff/{id}/toggle-status', [StaffController::class, 'toggleStatus']);
        Route::post('/staff/{id}/signature', [StaffController::class, 'uploadSignature']);
        Route::delete('/staff/{id}/signature', [StaffController::class, 'removeSignature']);
        Route::apiResource('staff', StaffController::class);

        // Reports Module
        Route::get('/reports/outstanding', [ReportController::class, 'outstanding']);
        Route::get('/reports/sales', [ReportController::class, 'sales']);
        Route::get('/reports/repairs', [ReportController::class, 'repairs']);
        Route::get('/reports/inventory', [ReportController::class, 'inventory']);
        Route::get('/reports/expenses', [ReportController::class, 'expenses']);
        Route::get('/reports/payments', [ReportController::class, 'payments']);
        Route::get('/reports/customers', [ReportController::class, 'customers']);
        Route::get('/reports/warranties', [ReportController::class, 'warranties']);
        Route::get('/reports/export', [ReportController::class, 'export']);

        // Cash & Money Management (Daily Cash Register / Day Book)
        Route::get('/cash-register/summary', [CashRegisterController::class, 'summary']);
        Route::post('/cash-register/open', [CashRegisterController::class, 'openDay']);
        Route::post('/cash-register/transactions', [CashRegisterController::class, 'addTransaction']);
        Route::delete('/cash-register/transactions/{id}', [CashRegisterController::class, 'deleteTransaction']);
        Route::post('/cash-register/close', [CashRegisterController::class, 'closeDay']);
        Route::post('/cash-register/reopen', [CashRegisterController::class, 'reopenDay']);
        Route::get('/cash-register/history', [CashRegisterController::class, 'history']);
    });
});


