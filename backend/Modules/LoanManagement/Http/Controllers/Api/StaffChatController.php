<?php

namespace Modules\LoanManagement\Http\Controllers\Api;

use Illuminate\Routing\Controller;
use Modules\LoanManagement\Entities\LoanChatThread;
use Modules\LoanManagement\Http\Requests\StoreChatMessageRequest;
use Modules\LoanManagement\Http\Requests\StoreChatThreadRequest;
use Modules\LoanManagement\Http\Resources\ChatMessageResource;
use Modules\LoanManagement\Http\Resources\ChatThreadResource;
use Modules\LoanManagement\Services\LoanChatService;

class StaffChatController extends Controller
{
    public function __construct(
        protected LoanChatService $chat,
    ) {
    }

    public function index()
    {
        $staff = request()->user();
        $threads = $this->chat->listStaffThreads($staff);

        return response()->json([
            'success' => true,
            'message' => 'Chats loaded',
            'data' => ChatThreadResource::collection($threads),
        ]);
    }

    public function store(StoreChatThreadRequest $request)
    {
        $staff = $request->user();
        $payload = $request->validated();

        $thread = $this->chat->createThread($payload, 'staff', (int)($staff->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat created',
            'data' => (new ChatThreadResource($thread))->toArray($request),
        ]);
    }

    public function show($thread)
    {
        $staff = request()->user();
        $data = $this->chat->showThread((int)$thread, 'staff', (int)($staff->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat loaded',
            'data' => [
                'thread' => (new ChatThreadResource($data['thread']))->toArray(request()),
                'messages' => ChatMessageResource::collection($data['messages']),
            ],
        ]);
    }

    public function destroyEmpty($thread)
    {
        $staff = request()->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);

        $raw = (string)env('ADMINISTRATOR_USERNAMES', '');
        $allowed = collect(explode(',', $raw))
            ->map(fn ($v) => strtolower(trim((string)$v)))
            ->filter()
            ->values()
            ->all();

        $staffId = (int)($staff->id ?? 0);
        $username = strtolower(trim((string)($staff->username ?? $staff->email ?? $staff->name ?? '')));
        $isAdmin = in_array($username, $allowed, true);
        $isAssigned = $threadModel->staff_id !== null && (int)$threadModel->staff_id === $staffId;
        $isCreator = (string)($threadModel->created_by_type ?? '') === 'staff' && (int)($threadModel->created_by_id ?? 0) === $staffId;
        if (!$isAdmin && !$isAssigned && !$isCreator) {
            return response()->json([
                'success' => false,
                'message' => 'Forbidden',
                'data' => (object)[],
            ], 403);
        }

        $hasMessages = $threadModel->messages()->exists();
        if ($hasMessages || (string)($threadModel->last_message ?? '') !== '') {
            return response()->json([
                'success' => false,
                'message' => 'This chat already has messages and cannot be deleted. You can close it instead.',
                'data' => (object)[],
            ], 422);
        }

        $threadModel->delete();

        return response()->json([
            'success' => true,
            'message' => 'Empty chat removed',
            'data' => (object)[],
        ]);
    }

    public function sendMessage(StoreChatMessageRequest $request, $thread)
    {
        $staff = $request->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);

        // If assigned, only assigned staff can reply. Admin checks should be enforced by middleware/policies.
        if ($threadModel->staff_id !== null && (int)$threadModel->staff_id !== (int)($staff->id ?? 0)) {
            abort(403, 'Forbidden');
        }

        $type = (string)$request->input('message_type');

        if ($type === 'text') {
            $msg = $this->chat->sendTextMessage($threadModel, 'staff', (int)($staff->id ?? 0), (string)$request->input('message'));
        } elseif ($type === 'location') {
            $msg = $this->chat->sendLocationMessage(
                $threadModel,
                'staff',
                (int)($staff->id ?? 0),
                $request->input('latitude'),
                $request->input('longitude'),
                $request->input('location_address', $request->input('address')),
                $request->input('message'),
            );
        } elseif ($type === 'audio') {
            $msg = $this->chat->sendAudioMessage(
                $threadModel,
                'staff',
                (int)($staff->id ?? 0),
                $request->file('file'),
                $request->input('audio_duration_seconds', $request->input('duration_seconds')),
            );
        } else {
            $msg = $this->chat->sendFileMessage(
                $threadModel,
                'staff',
                (int)($staff->id ?? 0),
                $request->file('file'),
                $type,
                $request->input('message'),
            );
        }

        return response()->json([
            'success' => true,
            'message' => 'Message sent',
            'data' => (new ChatMessageResource($msg))->toArray($request),
        ]);
    }

    public function markRead($thread)
    {
        $staff = request()->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        $this->chat->markAsRead($threadModel, 'staff', (int)($staff->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Marked as read',
            'data' => (object)[],
        ]);
    }

    public function close($thread)
    {
        $staff = request()->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        $this->chat->closeThread($threadModel, 'staff:' . (int)($staff->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat closed',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }

    public function reopen($thread)
    {
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        $this->chat->reopenThread($threadModel);

        return response()->json([
            'success' => true,
            'message' => 'Chat reopened',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }

    public function assign($thread)
    {
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        $staffId = (int)request()->input('staff_id');
        $this->chat->assignStaff($threadModel, $staffId);

        return response()->json([
            'success' => true,
            'message' => 'Assigned',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }
}
