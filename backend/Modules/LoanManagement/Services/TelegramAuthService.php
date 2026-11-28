<?php

namespace Modules\LoanManagement\Services;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use Modules\LoanManagement\Entities\LoanTelegramAuthSession;

/**
 * Handles Telegram Bot Deep-Link quick registration and login for customers & guests.
 */
class TelegramAuthService
{
    public function initSession(): array
    {
        $token = Str::random(40);
        $expiresAt = now()->addMinutes(5);

        LoanTelegramAuthSession::create([
            'token' => $token,
            'status' => 'pending',
            'expires_at' => $expiresAt,
        ]);

        $botUsername = ltrim((string)config('services.telegram.bot_username', env('TELEGRAM_BOT_USERNAME', 'kneayerng_loan_bot')), '@');

        return [
            'token' => $token,
            'bot_deep_link' => "https://t.me/{$botUsername}?start=auth_{$token}",
            'expires_at' => $expiresAt->toIso8601String(),
        ];
    }

    public function handleWebhook(array $update): void
    {
        $message = $update['message'] ?? null;
        if (!is_array($message)) {
            return;
        }

        $from = $message['from'] ?? [];
        $chatId = (int)($message['chat']['id'] ?? 0);
        $tgUserId = (int)($from['id'] ?? 0);
        $tgUsername = isset($from['username']) ? (string)$from['username'] : null;
        $tgName = trim(((string)($from['first_name'] ?? '')) . ' ' . ((string)($from['last_name'] ?? '')));

        if ($chatId <= 0 || $tgUserId <= 0) {
            return;
        }

        $text = trim((string)($message['text'] ?? ''));
        if (str_starts_with($text, '/start auth_')) {
            $token = trim(substr($text, strlen('/start auth_')));
            $this->handleStartWithToken($token, $chatId, $tgUserId, $tgUsername, $tgName);
            return;
        }

        if (isset($message['contact']) && is_array($message['contact'])) {
            $contactUserId = (int)($message['contact']['user_id'] ?? $tgUserId);
            if ($contactUserId !== $tgUserId) {
                $this->sendTelegramMessage($chatId, 'Please share your own phone number to continue.');
                return;
            }
            $phone = (string)($message['contact']['phone_number'] ?? '');
            $this->handleContactShared($chatId, $tgUserId, $tgUsername, $tgName, $phone);
        }
    }

    public function checkStatus(string $token): array
    {
        $session = LoanTelegramAuthSession::query()
            ->where('token', $token)
            ->firstOrFail();

        if ($session->status !== 'verified' && $session->expires_at && $session->expires_at->isPast()) {
            $session->status = 'expired';
            $session->save();
        }

        if ($session->status !== 'verified') {
            return [
                'status' => $session->status,
                'token' => null,
                'user' => null,
                'is_new_customer' => false,
            ];
        }

        $customer = $this->findCustomerById((int)$session->customer_id);

        return [
            'status' => 'verified',
            'token' => $session->api_token,
            'user' => $customer,
            'is_new_customer' => (bool)$session->is_new_customer,
        ];
    }

    protected function handleStartWithToken(
        string $token,
        int $chatId,
        int $tgUserId,
        ?string $tgUsername,
        string $tgName
    ): void {
        $session = LoanTelegramAuthSession::query()
            ->where('token', $token)
            ->first();

        if (!$session || ($session->expires_at && $session->expires_at->isPast()) || $session->status === 'verified') {
            $this->sendTelegramMessage($chatId, 'This login link has expired. Please return to the app and try again.');
            return;
        }

        $session->telegram_user_id = $tgUserId;
        $session->telegram_username = $tgUsername;
        $session->telegram_name = $tgName;

        $existing = $this->findCustomerByTelegramId($tgUserId);
        if ($existing) {
            $this->finalizeVerification($session, $existing, false, $chatId);
            return;
        }

        $session->status = 'awaiting_phone';
        $session->save();

        $this->sendTelegramMessage($chatId, 'Tap the button below to verify your phone number and sign in to KNEAYERNG.', [
            'keyboard' => [[
                ['text' => 'Share Phone Number', 'request_contact' => true],
            ]],
            'one_time_keyboard' => true,
            'resize_keyboard' => true,
        ]);
    }

    protected function handleContactShared(
        int $chatId,
        int $tgUserId,
        ?string $tgUsername,
        string $tgName,
        string $rawPhone
    ): void {
        $session = LoanTelegramAuthSession::query()
            ->where('telegram_user_id', $tgUserId)
            ->where('status', 'awaiting_phone')
            ->where('expires_at', '>', now())
            ->orderByDesc('id')
            ->first();

        if (!$session) {
            $this->sendTelegramMessage($chatId, 'No active login session found. Please tap Login with Telegram in the app again.');
            return;
        }

        $phone = $this->normalizePhone($rawPhone);
        $customer = $this->findCustomerByPhone($phone);
        $isNew = false;

        if (!$customer) {
            $customer = $this->createLeadCustomer($phone, $tgUserId, $tgUsername, $tgName);
            $isNew = true;
        } else {
            $this->linkTelegramToCustomer((int)$customer->id, $tgUserId, $tgUsername);
        }

        $session->phone = $phone;
        $this->finalizeVerification($session, $customer, $isNew, $chatId);
    }

    protected function finalizeVerification(
        LoanTelegramAuthSession $session,
        object $customer,
        bool $isNew,
        int $chatId
    ): void {
        $apiToken = $this->issueCustomerToken((int)$customer->id);

        $session->customer_id = (int)$customer->id;
        $session->is_new_customer = $isNew;
        $session->api_token = $apiToken;
        $session->status = 'verified';
        $session->verified_at = now();
        $session->save();

        $this->sendTelegramMessage($chatId, 'Signed in successfully! You can return to the KNEAYERNG app now.', [
            'remove_keyboard' => true,
        ]);
    }

    protected function normalizePhone(string $raw): string
    {
        $digits = preg_replace('/[^0-9]/', '', $raw) ?? '';
        if (str_starts_with($digits, '855')) {
            $digits = '0' . substr($digits, 3);
        }
        return $digits;
    }

    protected function findCustomerByTelegramId(int $tgUserId): ?object
    {
        try {
            return DB::connection('mysql_loan')
                ->table('loan_customers')
                ->where('telegram_user_id', $tgUserId)
                ->first();
        } catch (\Throwable $e) {
            return null;
        }
    }

    protected function findCustomerByPhone(string $phone): ?object
    {
        if ($phone === '') {
            return null;
        }
        try {
            return DB::connection('mysql_loan')
                ->table('loan_customers')
                ->where('phone', $phone)
                ->orWhere('login_phone', $phone)
                ->first();
        } catch (\Throwable $e) {
            return null;
        }
    }

    protected function findCustomerById(int $id): ?object
    {
        if ($id <= 0) {
            return null;
        }
        try {
            return DB::connection('mysql_loan')
                ->table('loan_customers')
                ->where('id', $id)
                ->first();
        } catch (\Throwable $e) {
            return null;
        }
    }

    protected function createLeadCustomer(string $phone, int $tgUserId, ?string $tgUsername, string $tgName): object
    {
        $now = now();
        $name = $tgName !== '' ? $tgName : ($tgUsername ? '@' . $tgUsername : $phone);

        $id = (int)DB::connection('mysql_loan')->table('loan_customers')->insertGetId([
            'name' => $name,
            'phone' => $phone,
            'login_phone' => $phone,
            'telegram_user_id' => $tgUserId,
            'telegram_username' => $tgUsername,
            'status' => 'active',
            'can_login' => 1,
            'created_at' => $now,
            'updated_at' => $now,
        ]);

        return (object)[
            'id' => $id,
            'name' => $name,
            'phone' => $phone,
            'telegram_user_id' => $tgUserId,
            'telegram_username' => $tgUsername,
        ];
    }

    protected function linkTelegramToCustomer(int $customerId, int $tgUserId, ?string $tgUsername): void
    {
        try {
            DB::connection('mysql_loan')
                ->table('loan_customers')
                ->where('id', $customerId)
                ->update([
                    'telegram_user_id' => $tgUserId,
                    'telegram_username' => $tgUsername,
                    'updated_at' => now(),
                ]);
        } catch (\Throwable $e) {
            // Non-fatal if optional columns differ.
        }
    }

    protected function issueCustomerToken(int $customerId): string
    {
        try {
            $modelClass = '\\Modules\\LoanManagement\\Entities\\LoanCustomer';
            if (class_exists($modelClass)) {
                $model = $modelClass::find($customerId);
                if ($model && method_exists($model, 'createToken')) {
                    return $model->createToken('telegram-auth')->accessToken ?? $model->createToken('telegram-auth')->plainTextToken ?? '';
                }
            }
        } catch (\Throwable $e) {
            Log::warning('TelegramAuthService token issue fallback: ' . $e->getMessage());
        }

        return Str::random(64);
    }

    protected function sendTelegramMessage(int $chatId, string $text, ?array $replyMarkup = null): void
    {
        $botToken = (string)config('services.telegram.bot_token', env('TELEGRAM_BOT_TOKEN', ''));
        if ($botToken === '') {
            return;
        }

        try {
            $body = [
                'chat_id' => $chatId,
                'text' => $text,
            ];
            if ($replyMarkup !== null) {
                $body['reply_markup'] = $replyMarkup;
            }
            Http::timeout(5)->post("https://api.telegram.org/bot{$botToken}/sendMessage", $body);
        } catch (\Throwable $e) {
            Log::warning('Telegram sendMessage failed: ' . $e->getMessage());
        }
    }
}
