<?php

namespace Modules\LoanManagement\Http\Controllers\Api;

use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\LoanManagement\Services\LoanFeedService;

class FeedController extends Controller
{
    public function __construct(
        protected LoanFeedService $feed,
    ) {
    }

    // Public: No authentication required (cursor-paginated + Redis cached).
    public function publicIndex(Request $request)
    {
        $locationId = $request->query('location_id') ? (int)$request->query('location_id') : null;
        $postType = $request->query('post_type') ? (string)$request->query('post_type') : null;
        $cursor = $request->query('cursor') ? (int)$request->query('cursor') : null;
        $limit = (int)$request->query('limit', $request->query('per_page', 15));
        $customerId = $request->user('api') ? (int)$request->user('api')->id : null;

        $result = $this->feed->listPublicFeed($locationId, $postType, $customerId, $cursor, $limit);

        return response()->json([
            'success' => true,
            'message' => 'Feed loaded',
            'data' => $result['items'],
            'meta' => [
                'next_cursor' => $result['next_cursor'],
                'has_more' => $result['has_more'],
            ],
        ]);
    }

    public function publicShow(Request $request, $post)
    {
        $customerId = $request->user('api') ? (int)$request->user('api')->id : null;
        $item = $this->feed->showPublicPost((int)$post, $customerId);

        return response()->json([
            'success' => true,
            'message' => 'Post loaded',
            'data' => $item,
        ]);
    }

    public function publicComments(Request $request, $post)
    {
        $parentId = $request->query('parent_id') ? (int)$request->query('parent_id') : null;
        $limit = (int)$request->query('limit', 30);

        return response()->json([
            'success' => true,
            'message' => 'Comments loaded',
            'data' => $this->feed->listComments((int)$post, $parentId, $limit),
        ]);
    }

    public function recordView($post)
    {
        return response()->json([
            'success' => true,
            'message' => 'View recorded',
            'data' => $this->feed->incrementView((int)$post),
        ]);
    }

    // Customer authed: Facebook-style posts, reactions, comments, bookmarks, follow, share, moderation.
    public function customerStore(Request $request)
    {
        $validated = $request->validate([
            'location_id' => ['nullable', 'integer', 'min:1'],
            'location_name' => ['nullable', 'string', 'max:120'],
            'post_type' => ['nullable', 'in:photo,album,video,tips'],
            'title' => ['required', 'string', 'max:255'],
            'content' => ['nullable', 'string'],
            'thumbnail_url' => ['nullable', 'string', 'max:512'],
            'media_urls' => ['nullable', 'array'],
            'file' => ['nullable', 'file', 'max:20480'],
        ]);

        $created = $this->feed->createCustomerPost(
            $request->user(),
            $validated,
            $request->file('file')
        );

        return response()->json([
            'success' => true,
            'message' => 'Post published',
            'data' => $created,
        ]);
    }

    public function customerDestroy(Request $request, $post)
    {
        $this->feed->deleteCustomerPost((int)($request->user()->id ?? 0), (int)$post);

        return response()->json([
            'success' => true,
            'message' => 'Post deleted',
            'data' => (object)[],
        ]);
    }

    public function toggleLike(Request $request, $post)
    {
        $customerId = (int)($request->user()->id ?? 0);
        $reactionType = (string)$request->input('reaction_type', 'like');
        $result = $this->feed->toggleReaction((int)$post, $customerId, $reactionType);

        return response()->json([
            'success' => true,
            'message' => 'Updated',
            'data' => $result,
        ]);
    }

    public function toggleBookmark(Request $request, $post)
    {
        $customerId = (int)($request->user()->id ?? 0);
        return response()->json([
            'success' => true,
            'message' => 'Updated',
            'data' => $this->feed->toggleBookmark((int)$post, $customerId),
        ]);
    }

    public function toggleFollow(Request $request)
    {
        $validated = $request->validate([
            'target_type' => ['required', 'in:branch,business,author'],
            'target_id' => ['required', 'integer', 'min:1'],
        ]);
        $customerId = (int)($request->user()->id ?? 0);

        return response()->json([
            'success' => true,
            'message' => 'Updated',
            'data' => $this->feed->toggleFollow($customerId, $validated['target_type'], (int)$validated['target_id']),
        ]);
    }

    public function sharePost(Request $request, $post)
    {
        $validated = $request->validate([
            'caption' => ['nullable', 'string', 'max:500'],
        ]);
        $shared = $this->feed->sharePost((int)$post, $request->user(), $validated['caption'] ?? null);

        return response()->json([
            'success' => true,
            'message' => 'Post shared',
            'data' => $shared,
        ]);
    }

    public function storeComment(Request $request, $post)
    {
        $validated = $request->validate([
            'content' => ['required', 'string', 'max:2000'],
            'parent_comment_id' => ['nullable', 'integer', 'min:1'],
        ]);

        $customer = $request->user();
        $comment = $this->feed->addComment(
            (int)$post,
            'customer',
            (int)($customer->id ?? 0),
            (string)($customer->name ?? $customer->phone ?? 'Customer'),
            $validated['content'],
            $validated['parent_comment_id'] ?? null
        );

        return response()->json([
            'success' => true,
            'message' => 'Comment posted',
            'data' => $comment,
        ]);
    }

    public function report(Request $request)
    {
        $validated = $request->validate([
            'target_type' => ['required', 'in:post,comment'],
            'target_id' => ['required', 'integer', 'min:1'],
            'reason' => ['required', 'string', 'max:64'],
            'details' => ['nullable', 'string', 'max:500'],
        ]);

        $report = $this->feed->reportTarget(
            'customer',
            (int)($request->user()->id ?? 0),
            $validated['target_type'],
            (int)$validated['target_id'],
            $validated['reason'],
            $validated['details'] ?? null
        );

        return response()->json([
            'success' => true,
            'message' => 'Report submitted for moderation',
            'data' => $report,
        ]);
    }

    public function blockUser(Request $request)
    {
        $validated = $request->validate([
            'blocked_type' => ['nullable', 'in:customer,staff'],
            'blocked_id' => ['required', 'integer', 'min:1'],
        ]);

        $this->feed->blockActor(
            (int)($request->user()->id ?? 0),
            $validated['blocked_type'] ?? 'customer',
            (int)$validated['blocked_id']
        );

        return response()->json([
            'success' => true,
            'message' => 'User blocked',
            'data' => (object)[],
        ]);
    }

    public function presignUpload(Request $request)
    {
        $validated = $request->validate([
            'extension' => ['required', 'string', 'max:12'],
            'mime_type' => ['required', 'string', 'max:80'],
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Presigned upload generated',
            'data' => $this->feed->generatePresignedUpload($validated['extension'], $validated['mime_type']),
        ]);
    }

    // Staff authed: Manage feed posts & reports.
    public function staffIndex(Request $request)
    {
        $locationId = $request->query('location_id') ? (int)$request->query('location_id') : null;
        $items = $this->feed->listStaffPosts($request->user(), $locationId);

        return response()->json([
            'success' => true,
            'message' => 'Feed posts loaded',
            'data' => $items,
        ]);
    }

    public function store(Request $request)
    {
        $validated = $request->validate([
            'location_id' => ['nullable', 'integer', 'min:1'],
            'location_name' => ['nullable', 'string', 'max:120'],
            'post_type' => ['nullable', 'in:product_promo,photo,album,video,announcement,tips,share'],
            'shared_post_id' => ['nullable', 'integer', 'min:1'],
            'title' => ['required', 'string', 'max:255'],
            'content' => ['nullable', 'string'],
            'language' => ['nullable', 'string', 'max:10'],
            'country_code' => ['nullable', 'string', 'max:4'],
            'pos_product_id' => ['nullable', 'integer', 'min:1'],
            'price' => ['nullable', 'numeric', 'min:0'],
            'currency' => ['nullable', 'string', 'max:10'],
            'estimated_monthly_payment' => ['nullable', 'numeric', 'min:0'],
            'cta_type' => ['nullable', 'in:chat,call,telegram,none'],
            'cta_phone' => ['nullable', 'string', 'max:40'],
            'thumbnail_url' => ['nullable', 'string', 'max:512'],
            'media_urls' => ['nullable', 'array'],
            'visibility' => ['nullable', 'in:public,followers,branch'],
            'is_pinned' => ['nullable', 'boolean'],
            'send_push' => ['nullable', 'boolean'],
            'status' => ['nullable', 'in:draft,published,archived'],
            'file' => ['nullable', 'file', 'max:20480'],
        ]);

        $created = $this->feed->createPost(
            $request->user(),
            $validated,
            $request->file('file')
        );

        return response()->json([
            'success' => true,
            'message' => 'Post published',
            'data' => $created,
        ]);
    }

    public function destroy(Request $request, $post)
    {
        $this->feed->deletePost($request->user(), (int)$post);

        return response()->json([
            'success' => true,
            'message' => 'Post deleted',
            'data' => (object)[],
        ]);
    }

    public function reports(Request $request)
    {
        return response()->json([
            'success' => true,
            'message' => 'Reports loaded',
            'data' => $this->feed->listReports($request->user()),
        ]);
    }

    public function resolveReport(Request $request, $report)
    {
        $validated = $request->validate([
            'action' => ['required', 'in:hide_target,dismiss'],
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Report resolved',
            'data' => $this->feed->resolveReport($request->user(), (int)$report, $validated['action']),
        ]);
    }
}
