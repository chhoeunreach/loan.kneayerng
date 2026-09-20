<?php

namespace Modules\LoanManagement\Http\Controllers\Api;

use Illuminate\Routing\Controller;
use Modules\LoanManagement\Entities\LoanChatThread;
use Modules\LoanManagement\Http\Requests\StoreChatMessageRequest;
use Modules\LoanManagement\Http\Requests\StoreChatThreadRequest;
use Modules\LoanManagement\Http\Resources\ChatMessageResource;
use Modules\LoanManagement\Http\Resources\ChatThreadResource;
use Modules\LoanManagement\Services\LoanChatService;

class CustomerChatController extends Controller
{
    public function __construct(
        protected LoanChatService $chat,
    ) {
    }

    public function index()
    {
        $customer = request()->user();
        $threads = $this->chat->listCustomerThreads($customer);

        return response()->json([
            'success' => true,
            'message' => 'Chats loaded',
            'data' => ChatThreadResource::collection($threads),
        ]);
    }

    public function store(StoreChatThreadRequest $request)
    {
        $customer = $request->user();

        $payload = $request->validated();
        $payload['customer_id'] = (int)($customer->id ?? 0);

        $thread = $this->chat->createThread($payload, 'customer', (int)($customer->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat created',
            'data' => (new ChatThreadResource($thread))->toArray($request),
        ]);
    }

    public function show($thread)
    {
        $customer = request()->user();
        $data = $this->chat->showThread((int)$thread, 'customer', (int)($customer->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Chat loaded',
            'data' => [
                'thread' => (new ChatThreadResource($data['thread']))->toArray(request()),
                'messages' => ChatMessageResource::collection($data['messages']),
            ],
        ]);
    }

    public function sendMessage(StoreChatMessageRequest $request, $thread)
    {
        $customer = $request->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);

        if ((int)$threadModel->customer_id !== (int)($customer->id ?? 0)) {
            abort(403, 'Forbidden');
        }

        $type = (string)$request->input('message_type');

        if ($type === 'text') {
            $msg = $this->chat->sendTextMessage($threadModel, 'customer', (int)($customer->id ?? 0), (string)$request->input('message'));
        } elseif ($type === 'location') {
            $msg = $this->chat->sendLocationMessage(
                $threadModel,
                'customer',
                (int)($customer->id ?? 0),
                $request->input('latitude'),
                $request->input('longitude'),
                $request->input('location_address'),
                $request->input('message'),
            );
        } elseif ($type === 'audio') {
            $msg = $this->chat->sendAudioMessage(
                $threadModel,
                'customer',
                (int)($customer->id ?? 0),
                $request->file('file'),
                $request->input('audio_duration_seconds'),
            );
        } else {
            $msg = $this->chat->sendFileMessage(
                $threadModel,
                'customer',
                (int)($customer->id ?? 0),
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
        $customer = request()->user();
        $threadModel = LoanChatThread::query()->findOrFail((int)$thread);

        if ((int)$threadModel->customer_id !== (int)($customer->id ?? 0)) {
            abort(403, 'Forbidden');
        }

        $this->chat->markAsRead($threadModel, 'customer', (int)($customer->id ?? 0));

        return response()->json([
            'success' => true,
            'message' => 'Marked as read',
            'data' => (object)[],
        ]);
    }
}

