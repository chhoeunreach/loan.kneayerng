<?php

namespace Modules\LoanManagement\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class ChatThreadResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $messageCount = (int)($this->messages_count ?? 0);
        $lastMessage = (string)($this->last_message ?? '');
        $isEmpty = $messageCount === 0 && trim($lastMessage) === '';

        $user = $request->user();
        $staffId = (int)($user->id ?? 0);
        $viewerType = (string)($request->route()?->getPrefix() ?? '');

        $raw = (string)env('ADMINISTRATOR_USERNAMES', '');
        $allowed = collect(explode(',', $raw))
            ->map(fn ($v) => strtolower(trim((string)$v)))
            ->filter()
            ->values()
            ->all();
        $username = strtolower(trim((string)($user->username ?? $user->email ?? $user->name ?? '')));
        $isAdmin = in_array($username, $allowed, true);
        $isAssigned = $this->staff_id !== null && (int)$this->staff_id === $staffId;
        $isCreator = (string)($this->created_by_type ?? '') === 'staff' && (int)($this->created_by_id ?? 0) === $staffId;

        // Staff/admin can delete only empty chats, and only if admin/assigned/creator.
        $canDelete = $isEmpty && ($isAdmin || $isAssigned || $isCreator);

        return [
            'id' => (int)$this->id,
            'thread_number' => (string)($this->thread_number ?? ''),
            'customer_id' => $this->customer_id === null ? null : (int)$this->customer_id,
            'customer_name' => (string)($this->customer_name ?? ''),
            'staff_id' => $this->staff_id === null ? null : (int)$this->staff_id,
            'staff_name' => (string)($this->staff_name ?? ''),
            'loan_id' => $this->loan_id === null ? null : (int)$this->loan_id,
            'loan_number' => (string)($this->loan_number ?? ''),
            'subject' => (string)($this->subject ?? ''),
            'type' => (string)($this->type ?? ''),
            'status' => (string)($this->status ?? 'open'),
            'priority' => (string)($this->priority ?? 'normal'),
            'last_message' => (string)($this->last_message ?? ''),
            'last_message_type' => (string)($this->last_message_type ?? ''),
            'last_message_at' => $this->last_message_at ? $this->last_message_at->format('Y-m-d H:i:s') : null,
            'unread_count' => (int)($this->unread_count ?? 0),
            'message_count' => $messageCount,
            'can_delete' => (bool)$canDelete,
        ];
    }
}
