<?php

namespace Modules\LoanManagement\Http\Controllers\Api;

use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\LoanManagement\Entities\LoanChatThread;
use Modules\LoanManagement\Http\Requests\StoreChatMessageRequest;
use Modules\LoanManagement\Http\Requests\StoreChatThreadRequest;
use Modules\LoanManagement\Http\Resources\ChatMessageResource;
use Modules\LoanManagement\Http\Resources\ChatThreadResource;
use Modules\LoanManagement\Services\BranchPermissionService;
use Modules\LoanManagement\Services\LoanChatService;

class StaffChatController extends Controller
{
    public function __construct(
        protected LoanChatService $chat,
        protected BranchPermissionService $branchPerms,
    ) {
    }

    public function index(Request $request)
    {
        $staff = $request->user();
        $locationId = $request->query('location_id') ? (int)$request->query('location_id') : null;
        $scope = $request->query('scope') ? (string)$request->query('scope') : null;

        $threads = $this->chat->listStaffThreads($staff, $locationId, $scope);

        return response()->json([
            'success' => true,
            'message' => 'Chats loaded',
            'data' => ChatThreadResource::collection($threads),
        ]);
    }

    public function store(StoreChatThreadRequest $request)
    {
        $staff = $request->user();
        if (!$this->branchPerms->isOwnerOrAdmin($staff) && !$this->branchPerms->hasPermission($staff, 'loan.chat.reply')) {
            abort(403, 'Forbidden');
        }

        $payload = $request->validated();
        $thread = $this->chat->createThread($payload, 'staff', (int)($staff->id ?? 0), $staff);

        return response()->json([
            'success' => true,
            'message' => 'Chat created',
            'data' => (new ChatThreadResource($thread))->toArray($request),
        ]);
    }

    public function show($thread)
    {
        $staff = request()->user();
        $data = $this->chat->showThread((int)$thread, 'staff', (int)($staff->id ?? 0), $staff);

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

        $staffId = (int)($staff->id ?? 0);
        $isAdmin = $this->branchPerms->isOwnerOrAdmin($staff);
        $isAssigned = $threadModel->staff_id !== null && (int)$threadModel->staff_id === $staffId;
        $isCreator = (string)($threadModel->created_by_type ?? '') === 'staff' && (int)($threadModel->created_by_id ?? 0) === $staffId;

        if (!$this->branchPerms->canAccessLocation($staff, $threadModel->location_id) || (!$isAdmin && !$isAssigned && !$isCreator)) {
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
        $this->chat->assertStaffCanAccessThread($staff, $threadModel, 'loan.chat.reply');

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
        $this->chat->assertStaffCanAccessThread($staff, $threadModel, 'loan.chat.view');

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
        $this->chat->assertStaffCanAccessThread($staff, $threadModel, 'loan.chat.close');

        $this->chat->closeThread($threadModel, 'staff:' . (int)($staff->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat closed',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }

    public function reopen($thread)
    {
        $staff = request()->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        $this->chat->assertStaffCanAccessThread($staff, $threadModel, 'loan.chat.close');

        $this->chat->reopenThread($threadModel);

        return response()->json([
            'success' => true,
            'message' => 'Chat reopened',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }

    public function assign($thread)
    {
        $staff = request()->user();
        if (!$this->branchPerms->isOwnerOrAdmin($staff) && !$this->branchPerms->hasPermission($staff, 'loan.chat.assign')) {
            abort(403, 'You do not have permission to assign chats.');
        }

        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);
        if (!$this->branchPerms->canAccessLocation($staff, $threadModel->location_id)) {
            abort(403, 'Branch access denied.');
        }

        $staffId = (int)request()->input('staff_id');
        if ($staffId <= 0) {
            abort(422, 'staff_id is required.');
        }

        $this->chat->assignStaff($threadModel, $staffId);

        return response()->json([
            'success' => true,
            'message' => 'Assigned',
            'data' => (new ChatThreadResource($threadModel))->toArray(request()),
        ]);
    }
}
