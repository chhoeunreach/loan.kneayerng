<?php

namespace Modules\LoanManagement\Services;

use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Modules\LoanManagement\Entities\LoanChatMessage;
use Modules\LoanManagement\Entities\LoanChatParticipant;
use Modules\LoanManagement\Entities\LoanChatThread;

class LoanChatService
{
    public function __construct(
        protected FileUploadService $files,
        protected BranchPermissionService $branchPerms,
        protected LoanNotificationService $notifications,
    ) {
    }

    public function listCustomerThreads($customer)
    {
        $customerId = (int)($customer->id ?? 0);

        return LoanChatThread::query()
            ->withCount('messages')
            ->where('customer_id', $customerId)
            ->orderByDesc('last_message_at')
            ->orderByDesc('id')
            ->get()
            ->map(function (LoanChatThread $t) {
                $t->unread_count = (int)($t->unread_customer_count ?? 0);
                return $t;
            });
    }

    public function listStaffThreads($staff, ?int $locationId = null, ?string $scope = null)
    {
        if (!$this->branchPerms->isOwnerOrAdmin($staff)
            && !$this->branchPerms->hasPermission($staff, 'loan.chat.view')
            && !$this->branchPerms->hasPermission($staff, 'loan.chat.view_all')) {
            abort(403, 'You do not have permission to view chats.');
        }

        $staffId = (int)($staff->id ?? 0);
        $businessId = $this->branchPerms->getBusinessId($staff);
        $requestedLocation = $this->branchPerms->resolveRequestedLocationId($staff, $locationId);
        $canViewAllInBranch = $this->branchPerms->isOwnerOrAdmin($staff)
            || $this->branchPerms->hasPermission($staff, 'loan.chat.view_all');

        $query = LoanChatThread::query()->withCount('messages');

        if ($businessId) {
            $query->where(function ($q) use ($businessId) {
                $q->whereNull('business_id')->orWhere('business_id', $businessId);
            });
        }

        if ($requestedLocation !== null) {
            $query->where('location_id', $requestedLocation);
        } else {
            $permitted = $this->branchPerms->getPermittedLocationIds($staff);
            if (is_array($permitted)) {
                if (empty($permitted)) {
                    return collect();
                }
                $query->where(function ($q) use ($permitted) {
                    $q->whereNull('location_id')->orWhereIn('location_id', $permitted);
                });
            }
        }

        if ($scope === 'mine') {
            $query->where('staff_id', $staffId);
        } elseif ($scope === 'unassigned') {
            $query->whereNull('staff_id');
        } elseif (!$canViewAllInBranch) {
            $query->where(function ($q) use ($staffId) {
                $q->whereNull('staff_id')->orWhere('staff_id', $staffId);
            });
        }

        return $query
            ->orderByDesc('last_message_at')
            ->orderByDesc('id')
            ->get()
            ->map(function (LoanChatThread $t) {
                $t->unread_count = (int)($t->unread_staff_count ?? 0);
                return $t;
            });
    }

    public function createThread(array $data, $creatorType, $creatorId, $actor = null): LoanChatThread
    {
        return DB::connection('mysql_loan')->transaction(function () use ($data, $creatorType, $creatorId, $actor) {
            $businessId = isset($data['business_id']) ? (int)$data['business_id'] : $this->branchPerms->getBusinessId($actor);
            $locationId = isset($data['location_id']) ? (int)$data['location_id'] : null;

            if ($creatorType === 'staff' && $actor && $locationId !== null) {
                $locationId = $this->branchPerms->resolveRequestedLocationId($actor, $locationId);
            }

            if ($locationId === null && !empty($data['loan_id'])) {
                $locationId = $this->resolveLoanLocationId((int)$data['loan_id']);
            }

            $thread = LoanChatThread::create([
                'thread_number' => null,
                'business_id' => $businessId,
                'location_id' => $locationId,
                'customer_id' => $data['customer_id'] ?? null,
                'staff_id' => $data['staff_id'] ?? null,
                'loan_id' => $data['loan_id'] ?? null,
                'subject' => $data['subject'] ?? null,
                'type' => $data['type'] ?? 'customer_staff',
                'status' => 'open',
                'priority' => $data['priority'] ?? 'normal',
                'created_by_type' => (string)$creatorType,
                'created_by_id' => (int)$creatorId,
            ]);

            $thread->thread_number = 'CHT-' . str_pad((string)$thread->id, 6, '0', STR_PAD_LEFT);
            $thread->save();

            $this->ensureParticipant($thread, $creatorType, $creatorId, null);

            if (!empty($thread->customer_id)) {
                $this->ensureParticipant($thread, 'customer', (int)$thread->customer_id, null);
            }
            if (!empty($thread->staff_id)) {
                $this->ensureParticipant($thread, 'staff', (int)$thread->staff_id, null);
            }

            return $thread;
        });
    }

    public function showThread($threadId, $viewerType, $viewerId, $viewerModel = null): array
    {
        $thread = LoanChatThread::query()->findOrFail($threadId);

        if ($viewerType === 'customer') {
            if ((int)$thread->customer_id !== (int)$viewerId) {
                abort(403, 'Forbidden');
            }
        } else {
            $this->assertStaffCanAccessThread($viewerModel, $thread, 'loan.chat.view');
        }

        $messages = $thread->messages()
            ->orderBy('id')
            ->get();

        return ['thread' => $thread, 'messages' => $messages];
    }

    public function assertStaffCanAccessThread($staff, LoanChatThread $thread, string $permission = 'loan.chat.view'): void
    {
        if (!$staff) {
            abort(403, 'Forbidden');
        }

        if ($this->branchPerms->isOwnerOrAdmin($staff)) {
            $businessId = $this->branchPerms->getBusinessId($staff);
            if ($businessId && $thread->business_id && (int)$thread->business_id !== $businessId) {
                abort(403, 'Forbidden');
            }
            return;
        }

        if (!$this->branchPerms->hasPermission($staff, $permission)
            && !$this->branchPerms->hasPermission($staff, 'loan.chat.view_all')) {
            abort(403, 'Forbidden');
        }

        if (!$this->branchPerms->canAccessLocation($staff, $thread->location_id)) {
            abort(403, 'Branch access denied.');
        }

        $canViewAll = $this->branchPerms->hasPermission($staff, 'loan.chat.view_all');
        if (!$canViewAll && $thread->staff_id !== null && (int)$thread->staff_id !== (int)($staff->id ?? 0)) {
            abort(403, 'This chat is assigned to another staff member.');
        }
    }

    public function sendTextMessage(LoanChatThread $thread, $senderType, $senderId, $message): LoanChatMessage
    {
        $message = (string)$message;
        if (trim($message) === '') {
            abort(422, 'Message is required');
        }

        $msg = LoanChatMessage::create([
            'thread_id' => (int)$thread->id,
            'sender_type' => (string)$senderType,
            'sender_id' => (int)$senderId,
            'sender_name_snapshot' => null,
            'message' => $message,
            'message_type' => 'text',
            'is_read' => false,
        ]);

        $this->afterSend($thread, $msg, $senderType);
        return $msg;
    }

    public function sendFileMessage(
        LoanChatThread $thread,
        $senderType,
        $senderId,
        UploadedFile $file,
        $messageType,
        $message = null,
        $metadata = []
    ): LoanChatMessage {
        $upload = $this->files->uploadChatAttachment($file, $messageType === 'audio' ? 'chat_audio' : 'chat_attachment');

        $msg = LoanChatMessage::create([
            'thread_id' => (int)$thread->id,
            'sender_type' => (string)$senderType,
            'sender_id' => (int)$senderId,
            'sender_name_snapshot' => null,
            'message' => $message ? (string)$message : null,
            'message_type' => (string)$messageType,
            'file_id' => $upload['id'],
            'file_url' => $upload['url'],
            'file_name' => $upload['name'],
            'file_mime' => $upload['mime'],
            'file_size' => $upload['size'],
            'metadata' => $metadata ?: null,
            'is_read' => false,
        ]);

        $this->afterSend($thread, $msg, $senderType);
        return $msg;
    }

    public function sendAudioMessage(LoanChatThread $thread, $senderType, $senderId, UploadedFile $file, $duration = null): LoanChatMessage
    {
        $msg = $this->sendFileMessage($thread, $senderType, $senderId, $file, 'audio', null, []);
        $msg->audio_duration_seconds = $duration === null ? null : (int)$duration;
        $msg->save();
        $this->updateLastMessage($thread, $msg);
        return $msg;
    }

    public function sendLocationMessage(
        LoanChatThread $thread,
        $senderType,
        $senderId,
        $lat,
        $lng,
        $address = null,
        $message = null
    ): LoanChatMessage {
        $msg = LoanChatMessage::create([
            'thread_id' => (int)$thread->id,
            'sender_type' => (string)$senderType,
            'sender_id' => (int)$senderId,
            'sender_name_snapshot' => null,
            'message' => $message ? (string)$message : null,
            'message_type' => 'location',
            'latitude' => $lat,
            'longitude' => $lng,
            'location_address' => $address ? (string)$address : null,
            'is_read' => false,
        ]);

        $this->afterSend($thread, $msg, $senderType);
        return $msg;
    }

    public function markAsRead(LoanChatThread $thread, $viewerType, $viewerId): void
    {
        $this->ensureParticipant($thread, $viewerType, $viewerId, null, ['last_read_at' => now()]);
        $this->resetUnreadCount($thread, $viewerType);
    }

    public function assignStaff(LoanChatThread $thread, $staffId): LoanChatThread
    {
        $thread->staff_id = (int)$staffId;
        $thread->save();
        $this->ensureParticipant($thread, 'staff', (int)$staffId, null);

        $this->notifications->notifyUser(
            'staff',
            (int)$staffId,
            'chat',
            'Chat Assigned to You',
            "Thread {$thread->thread_number} was assigned to you.",
            ['thread_id' => $thread->id],
            $thread->business_id,
            $thread->location_id
        );

        return $thread;
    }

    public function closeThread(LoanChatThread $thread, $closedBy): LoanChatThread
    {
        $thread->status = 'closed';
        $thread->closed_at = now();
        $thread->closed_by = (string)$closedBy;
        $thread->save();
        return $thread;
    }

    public function reopenThread(LoanChatThread $thread): LoanChatThread
    {
        $thread->status = 'open';
        $thread->closed_at = null;
        $thread->closed_by = null;
        $thread->save();
        return $thread;
    }

    public function updateLastMessage(LoanChatThread $thread, LoanChatMessage $message): void
    {
        $preview = (string)($message->message ?? '');
        if ($preview === '' && $message->message_type !== 'text') {
            $preview = '[' . ucfirst((string)$message->message_type) . ']';
        }
        $thread->last_message = Str::limit($preview, 200);
        $thread->last_message_type = (string)($message->message_type ?? 'text');
        $thread->last_message_at = now();
        $thread->save();
    }

    public function increaseUnreadCount(LoanChatThread $thread, $senderType): void
    {
        if ($senderType === 'customer') {
            $thread->unread_staff_count = ((int)$thread->unread_staff_count) + 1;
        } else {
            $thread->unread_customer_count = ((int)$thread->unread_customer_count) + 1;
        }
        $thread->save();
    }

    public function resetUnreadCount(LoanChatThread $thread, $viewerType): void
    {
        if ($viewerType === 'customer') {
            $thread->unread_customer_count = 0;
        } else {
            $thread->unread_staff_count = 0;
        }
        $thread->save();
    }

    protected function afterSend(LoanChatThread $thread, LoanChatMessage $msg, $senderType): void
    {
        $this->ensureParticipant($thread, $senderType, (int)$msg->sender_id, null, ['last_read_at' => now()]);
        $this->updateLastMessage($thread, $msg);
        $this->increaseUnreadCount($thread, $senderType);

        if ($senderType === 'customer' && $thread->staff_id) {
            $this->notifications->notifyUser(
                'staff',
                (int)$thread->staff_id,
                'chat',
                'New Customer Message',
                Str::limit((string)($msg->message ?: '[Attachment]'), 120),
                ['thread_id' => $thread->id, 'customer_id' => $thread->customer_id],
                $thread->business_id,
                $thread->location_id
            );
        } elseif ($senderType !== 'customer' && $thread->customer_id) {
            $this->notifications->notifyUser(
                'customer',
                (int)$thread->customer_id,
                'chat',
                'New Reply from Shop',
                Str::limit((string)($msg->message ?: '[Attachment]'), 120),
                ['thread_id' => $thread->id],
                $thread->business_id,
                $thread->location_id
            );
        }
    }

    protected function resolveLoanLocationId(int $loanId): ?int
    {
        try {
            $loan = DB::connection('mysql_loan')->table('loans')->where('id', $loanId)->first();
            if ($loan) {
                $loc = $loan->business_location_id ?? $loan->location_id ?? null;
                return $loc ? (int)$loc : null;
            }
        } catch (\Throwable $e) {
            return null;
        }
        return null;
    }

    protected function ensureParticipant(
        LoanChatThread $thread,
        string $type,
        int $id,
        ?string $nameSnapshot,
        array $extraUpdates = []
    ): void {
        if ($id <= 0) {
            return;
        }

        LoanChatParticipant::query()->updateOrCreate(
            ['thread_id' => (int)$thread->id, 'participant_type' => $type, 'participant_id' => $id],
            array_merge([
                'participant_name_snapshot' => $nameSnapshot,
                'joined_at' => now(),
            ], $extraUpdates),
        );
    }
}
