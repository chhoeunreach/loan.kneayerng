<?php

use Illuminate\Support\Facades\Route;
use Modules\LoanManagement\Http\Controllers\Api\CustomerChatController;
use Modules\LoanManagement\Http\Controllers\Api\StaffChatController;

Route::prefix('loan-management')->group(function () {
    Route::prefix('customer')->middleware(['auth:api'])->group(function () {
        Route::get('chats', [CustomerChatController::class, 'index']);
        Route::post('chats', [CustomerChatController::class, 'store']);
        Route::get('chats/{thread}', [CustomerChatController::class, 'show']);
        Route::post('chats/{thread}/messages', [CustomerChatController::class, 'sendMessage']);
        Route::post('chats/{thread}/read', [CustomerChatController::class, 'markRead']);
    });

    Route::middleware(['auth:api'])->group(function () {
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
    });
});
