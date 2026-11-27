<?php

use Illuminate\Support\Facades\Route;
use Modules\LoanManagement\Http\Controllers\Api\AuthProfileController;
use Modules\LoanManagement\Http\Controllers\Api\CustomerChatController;
use Modules\LoanManagement\Http\Controllers\Api\CustomerLocationRequestController;
use Modules\LoanManagement\Http\Controllers\Api\CustomerPaymentController;
use Modules\LoanManagement\Http\Controllers\Api\NotificationController;
use Modules\LoanManagement\Http\Controllers\Api\StaffChatController;
use Modules\LoanManagement\Http\Controllers\Api\StaffLocationRequestController;
use Modules\LoanManagement\Http\Controllers\Api\StaffPaymentProofController;

Route::prefix('loan-management')->group(function () {
    // Public bank/KHQR callback (authenticated via X-Webhook-Secret header).
    Route::post('webhooks/khqr', [CustomerPaymentController::class, 'khqrWebhook']);

    Route::prefix('customer')->middleware(['auth:api'])->group(function () {
        Route::get('chats', [CustomerChatController::class, 'index']);
        Route::post('chats', [CustomerChatController::class, 'store']);
        Route::get('chats/{thread}', [CustomerChatController::class, 'show']);
        Route::post('chats/{thread}/messages', [CustomerChatController::class, 'sendMessage']);
        Route::post('chats/{thread}/read', [CustomerChatController::class, 'markRead']);

        // Customer KHQR & Payment Proof Submissions
        Route::get('payment-submissions', [CustomerPaymentController::class, 'index']);
        Route::post('payments/khqr', [CustomerPaymentController::class, 'generateKhqr']);
        Route::get('payments/{reference}/status', [CustomerPaymentController::class, 'status']);
        Route::post('payments/proof', [CustomerPaymentController::class, 'submitProof']);

        // Customer Notifications & Device Tokens
        Route::get('notifications', [NotificationController::class, 'index']);
        Route::post('notifications/{notification}/read', [NotificationController::class, 'markRead']);
        Route::post('notifications/read-all', [NotificationController::class, 'markAllRead']);
        Route::post('device-tokens', [NotificationController::class, 'registerToken']);
        Route::delete('device-tokens', [NotificationController::class, 'deactivateToken']);

        // Consent-Based Live Location Sharing
        Route::get('location-requests/pending', [CustomerLocationRequestController::class, 'pending']);
        Route::post('location-requests/{locationRequest}/respond', [CustomerLocationRequestController::class, 'respond']);
        Route::post('location-requests/{locationRequest}/ping', [CustomerLocationRequestController::class, 'ping']);
        Route::post('location-requests/{locationRequest}/stop', [CustomerLocationRequestController::class, 'stop']);
    });

    Route::middleware(['auth:api'])->group(function () {
        // Staff POS 6.12 Role, Permission & Accessible Branches
        Route::get('me', [AuthProfileController::class, 'staffProfile']);

        // Staff Chats (Branch & Permission Scoped)
        Route::get('chats', [StaffChatController::class, 'index']);
        Route::post('chats', [StaffChatController::class, 'store']);
        Route::get('chats/{thread}', [StaffChatController::class, 'show']);
        Route::delete('chats/{thread}', [StaffChatController::class, 'destroyEmpty']);
        Route::post('chats/{thread}/messages', [StaffChatController::class, 'sendMessage']);
        Route::post('chats/{thread}/read', [StaffChatController::class, 'markRead']);
        Route::post('chats/{thread}/close', [StaffChatController::class, 'close']);
        Route::post('chats/{thread}/reopen', [StaffChatController::class, 'reopen']);
        Route::post('chats/{thread}/assign', [StaffChatController::class, 'assign']);

        Route::prefix('telegram')->group(function () {
            Route::get('chats', [StaffChatController::class, 'index']);
            Route::post('chats', [StaffChatController::class, 'store']);
            Route::get('chats/{thread}', [StaffChatController::class, 'show']);
            Route::post('chats/{thread}/messages', [StaffChatController::class, 'sendMessage']);
            Route::post('chats/{thread}/read', [StaffChatController::class, 'markRead']);
        });

        // Staff Payment Proof Verification (Branch Scoped)
        Route::get('payments/proofs', [StaffPaymentProofController::class, 'index']);
        Route::post('payments/proofs/{submission}/review', [StaffPaymentProofController::class, 'review']);

        // Staff Notifications & Device Tokens
        Route::get('notifications', [NotificationController::class, 'index']);
        Route::post('notifications/{notification}/read', [NotificationController::class, 'markRead']);
        Route::post('notifications/read-all', [NotificationController::class, 'markAllRead']);
        Route::post('device-tokens', [NotificationController::class, 'registerToken']);
        Route::delete('device-tokens', [NotificationController::class, 'deactivateToken']);

        // Staff Live Location Requests (Branch & Permission Scoped)
        Route::post('location-requests', [StaffLocationRequestController::class, 'store']);
        Route::get('location-requests/{locationRequest}', [StaffLocationRequestController::class, 'show']);
        Route::post('location-requests/{locationRequest}/stop', [StaffLocationRequestController::class, 'stop']);
        Route::get('customers/{customer}/location-requests', [StaffLocationRequestController::class, 'customerHistory']);
    });
});
