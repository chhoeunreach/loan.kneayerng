import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/feed_repository.dart';
import '../../domain/models/feed_post_model.dart';
import '../widgets/feed_composer_widgets.dart';
import '../widgets/installment_post_fields.dart';

class StaffFeedManageScreen extends StatefulWidget {
  const StaffFeedManageScreen({super.key, this.openCreateOnLoad = false});

  final bool openCreateOnLoad;

  @override
  State<StaffFeedManageScreen> createState() => _StaffFeedManageScreenState();
}

class _StaffFeedManageScreenState extends State<StaffFeedManageScreen> {
  bool _loading = true;
  String? _error;
  List<FeedPostModel> _posts = const [];
  List<Map<String, dynamic>> _reports = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      if (widget.openCreateOnLoad && mounted) {
        _openCreateDialog();
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<FeedRepository>();
      final locationId = context.read<AuthProvider>().activeLocationId;
      final posts = await repo.getStaffPosts(locationId: locationId);
      List<Map<String, dynamic>> reports = const [];
      if (mounted && context.read<AuthProvider>().hasPermission('loan.feed.delete')) {
        try {
          reports = await repo.getReports();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _reports = reports;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateDialog() async {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final monthlyCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final installmentValues = <String, String>{};
    String postType = 'product_promo';
    String ctaType = 'chat';
    bool isPinned = false;
    bool sendPush = false;
    File? image;
    File? thumbnailFile;
    bool isVideo = false;
    String? sizeSummary;
    bool compressingPreview = false;
    bool saving = false;
    double? uploadProgress;
    String? uploadStage;
    final picker = ImagePicker();

    Future<void> pickMedia(
      StateSetter setModalState,
      ImageSource source, {
      bool pickVideo = false,
    }) async {
      setModalState(() => compressingPreview = true);
      try {
        final compressed = await pickAndCompressFeedImage(
          picker: picker,
          source: source,
          isVideo: pickVideo,
        );
        if (compressed != null) {
          setModalState(() {
            image = compressed.file;
            thumbnailFile = compressed.thumbnailFile;
            isVideo = compressed.isVideo;
            sizeSummary = compressed.sizeComparisonText;
            if (compressed.isVideo && postType != 'installment') {
              postType = 'video';
            }
          });
        }
      } finally {
        setModalState(() => compressingPreview = false);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Publish Shop News Feed Post',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: postType,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'product_promo', child: Text('Product Promo')),
                    DropdownMenuItem(
                        value: 'installment', child: Text('លក់រំលស់')),
                    DropdownMenuItem(
                        value: 'announcement', child: Text('Announcement')),
                    DropdownMenuItem(value: 'photo', child: Text('Photo')),
                    DropdownMenuItem(value: 'video', child: Text('Video')),
                    DropdownMenuItem(value: 'tips', child: Text('Tips')),
                  ],
                  onChanged: (v) =>
                      setModalState(() => postType = v ?? 'product_promo'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title / ឈ្មោះទំនិញ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final calcResult =
                        await showInstallmentCaptionCalculatorSheet(
                      ctx,
                      initialTitle: titleCtrl.text.trim(),
                      initialPrice: (postType == 'installment'
                              ? installmentValues['price']
                              : priceCtrl.text.trim()) ??
                          '',
                      allowInstallmentPost: true,
                    );
                    if (calcResult == null || !ctx.mounted) return;
                    setModalState(() {
                      if (calcResult.title.isNotEmpty) {
                        titleCtrl.text = calcResult.title;
                      }
                      priceCtrl.text = calcResult.price;
                      monthlyCtrl.text =
                          calcResult.amounts['monthly_12'] ?? '';
                      contentCtrl.text = calcResult.caption;
                      installmentValues
                        ..clear()
                        ..addAll(calcResult.amounts);
                      if (calcResult.useInstallmentPost) {
                        postType = 'installment';
                      }
                    });
                  },
                  icon: const Icon(Icons.calculate_outlined, size: 18),
                  label: Text(AppLocalizations.of(ctx).t('calcInstallmentLabel')),
                ),
                const SizedBox(height: 10),
                if (postType == 'installment') ...[
                  InstallmentPostFields(
                    values: installmentValues,
                    onChanged: (name, value) =>
                        setModalState(() => installmentValues[name] = value),
                  ),
                ] else ...[
                  TextField(
                    controller: contentCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Price (USD)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: monthlyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Est. Monthly',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: ctaType,
                  decoration: const InputDecoration(
                    labelText: 'Call-to-Action Button',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'chat', child: Text('Live Chat')),
                    DropdownMenuItem(value: 'call', child: Text('Phone Call')),
                    DropdownMenuItem(value: 'none', child: Text('None')),
                  ],
                  onChanged: (v) => setModalState(() => ctaType = v ?? 'chat'),
                ),
                if (ctaType == 'call') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Shop Phone',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                CheckboxListTile(
                  value: isPinned,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pin to top of News Feed'),
                  onChanged: (v) =>
                      setModalState(() => isPinned = v ?? false),
                ),
                CheckboxListTile(
                  value: sendPush,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send Push Notification to followers'),
                  onChanged: (v) =>
                      setModalState(() => sendPush = v ?? false),
                ),
                if (compressingPreview || image != null) ...[
                  const SizedBox(height: 8),
                  FeedImagePreviewBox(
                    image: image,
                    thumbnailFile: thumbnailFile,
                    isVideo: isVideo,
                    compressing: compressingPreview,
                    sizeSummary: sizeSummary,
                    onRemove: () {
                      if (saving) return;
                      setModalState(() {
                        image = null;
                        thumbnailFile = null;
                        isVideo = false;
                        sizeSummary = null;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: (saving || compressingPreview)
                            ? null
                            : () => pickMedia(
                                setModalState, ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined,
                            size: 18),
                        label: const Text('Photo'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: (saving || compressingPreview)
                            ? null
                            : () => pickMedia(
                                  setModalState,
                                  ImageSource.gallery,
                                  pickVideo: true,
                                ),
                        icon: const Icon(Icons.videocam_outlined, size: 18),
                        label: const Text('Video'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: (saving || compressingPreview)
                            ? null
                            : () =>
                                pickMedia(setModalState, ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined,
                            size: 18),
                        label: const Text('Camera'),
                      ),
                    ),
                  ],
                ),
                if (saving || uploadProgress != null) ...[
                  const SizedBox(height: 10),
                  FeedUploadProgressBanner(
                    progress: uploadProgress ?? 0.08,
                    stage: uploadStage ??
                        (image != null ? 'uploading' : 'publishing'),
                    sizeSummary: sizeSummary,
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: (saving || compressingPreview)
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty) {
                            AppSnackBar.showError(context, 'Title is required');
                            return;
                          }
                          final isInstallment = postType == 'installment';
                          if (isInstallment &&
                              !InstallmentPostFields.isValid(installmentValues)) {
                            AppSnackBar.showError(
                              context,
                              AppLocalizations.of(context)
                                  .t('installmentAmountsInvalid'),
                            );
                            return;
                          }
                          setModalState(() {
                            saving = true;
                            uploadProgress = 0.05;
                            uploadStage =
                                image != null ? 'compressing' : 'publishing';
                          });
                          try {
                            final locationId =
                                context.read<AuthProvider>().activeLocationId;
                            await context.read<FeedRepository>().createStaffPost(
                                  title: titleCtrl.text,
                                  content: isInstallment ? null : contentCtrl.text,
                                  postType: postType,
                                  locationId: locationId,
                                  price: isInstallment
                                      ? null
                                      : double.tryParse(priceCtrl.text.trim()),
                                  estimatedMonthlyPayment: isInstallment
                                      ? null
                                      : double.tryParse(monthlyCtrl.text.trim()),
                                  installmentAmounts: isInstallment
                                      ? Map.of(installmentValues)
                                      : null,
                                  ctaType: ctaType,
                                  ctaPhone: phoneCtrl.text,
                                  isPinned: isPinned,
                                  sendPush: sendPush,
                                  mediaFile: image,
                                  thumbnailFile: thumbnailFile,
                                  onProgress: (progress, stage) {
                                    if (ctx.mounted) {
                                      setModalState(() {
                                        uploadProgress = progress;
                                        uploadStage = stage;
                                      });
                                    }
                                  },
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              AppSnackBar.showSuccess(
                                  context, 'Post published');
                              _load();
                            }
                          } catch (e) {
                            if (mounted) {
                              AppSnackBar.showError(
                                  context, extractApiMessage(e));
                            }
                          } finally {
                            if (ctx.mounted) {
                              setModalState(() {
                                saving = false;
                                uploadProgress = null;
                                uploadStage = null;
                              });
                            }
                          }
                        },
                  child: Text(saving ? 'Publishing...' : 'Publish'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deletePost(FeedPostModel post) async {
    try {
      await context.read<FeedRepository>().deleteStaffPost(post.id);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Post deleted');
      _load();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _approvePost(FeedPostModel post) async {
    try {
      await context.read<FeedRepository>().approveStaffPost(post.id);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Post approved and published');
      _load();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _rejectPost(FeedPostModel post) async {
    try {
      await context.read<FeedRepository>().rejectStaffPost(post.id);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Post rejected');
      _load();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _resolveReport(int reportId, String action) async {
    try {
      await context.read<FeedRepository>().resolveReport(reportId, action);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Moderation action applied');
      _load();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCreate = auth.hasPermission('loan.feed.create');
    final canApprove = (auth.session?.isOwnerOrAdmin ?? false) ||
        auth.hasPermission('loan.feed.publish') ||
        canCreate ||
        auth.hasPermission('loan.feed.delete');
    final canDelete = auth.hasPermission('loan.feed.delete');

    final pendingPosts = _posts.where((p) => p.isPending).toList();
    final otherPosts = _posts.where((p) => !p.isPending).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('News Feed CMS'),
          actions: [
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Pending (${pendingPosts.length})'),
              Tab(text: 'Posts (${otherPosts.length})'),
              Tab(text: 'Reports (${_reports.length})'),
            ],
          ),
        ),
        floatingActionButton: canCreate
            ? FloatingActionButton.extended(
                onPressed: _openCreateDialog,
                icon: const Icon(Icons.add),
                label: const Text('New Post'),
              )
            : null,
        body: _loading && _posts.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _posts.isEmpty
                ? ErrorStateWidget(message: _error!, onRetry: _load)
                : TabBarView(
                    children: [
                      pendingPosts.isEmpty
                          ? const EmptyStateWidget(
                              message: 'No pending customer posts')
                          : ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: pendingPosts.length,
                              itemBuilder: (_, i) {
                                final post = pendingPosts[i];
                                final img = post.displayImageUrls.isNotEmpty
                                    ? post.displayImageUrls.first
                                    : '';
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            if (img.isNotEmpty) ...[
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: SizedBox(
                                                  width: 52,
                                                  height: 52,
                                                  child: AuthNetworkImage(
                                                    url: img,
                                                    memCacheWidth: 150,
                                                    fallback: const Icon(
                                                        Icons.image_outlined),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                            ],
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    post.title,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${post.authorName} (${post.authorType}) • ${post.postType}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: Color(0xFF667085),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (post.content.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            post.content,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                        if (canApprove) ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              OutlinedButton(
                                                onPressed: () =>
                                                    _rejectPost(post),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.red,
                                                ),
                                                child: const Text('Reject'),
                                              ),
                                              const SizedBox(width: 8),
                                              FilledButton.icon(
                                                onPressed: () =>
                                                    _approvePost(post),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      Colors.green.shade700,
                                                ),
                                                icon: const Icon(
                                                    Icons.check_rounded,
                                                    size: 18),
                                                label: const Text('Approve'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                      otherPosts.isEmpty
                          ? const EmptyStateWidget(message: 'No posts yet')
                          : ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: otherPosts.length,
                              itemBuilder: (_, i) {
                                final post = otherPosts[i];
                                final img = post.displayImageUrls.isNotEmpty
                                    ? post.displayImageUrls.first
                                    : '';
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ListTile(
                                    leading: img.isEmpty
                                        ? const CircleAvatar(
                                            child: Icon(Icons.article_outlined),
                                          )
                                        : ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: SizedBox(
                                              width: 52,
                                              height: 52,
                                              child: AuthNetworkImage(
                                                url: img,
                                                memCacheWidth: 150,
                                                fallback: const Icon(
                                                    Icons.image_outlined),
                                              ),
                                            ),
                                          ),
                                    title: Text(
                                      post.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${post.status.toUpperCase()} • ${post.postType} • ${post.likesCount} likes • ${AppFormatters.formatDate(post.publishedAt)}',
                                    ),
                                    trailing: canDelete
                                        ? IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline,
                                                color: Colors.red),
                                            onPressed: () => _deletePost(post),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                      _reports.isEmpty
                          ? const EmptyStateWidget(
                              message: 'No reported content')
                          : ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: _reports.length,
                              itemBuilder: (_, i) {
                                final r = _reports[i];
                                final id = int.tryParse('${r['id']}') ?? 0;
                                final status = '${r['status'] ?? 'open'}';
                                return Card(
                                  child: ListTile(
                                    title: Text(
                                        '${r['target_type']} #${r['target_id']} • ${r['reason']}'),
                                    subtitle: Text('Status: $status'),
                                    trailing: status == 'open' && canDelete
                                        ? Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextButton(
                                                onPressed: () => _resolveReport(
                                                    id, 'dismiss'),
                                                child: const Text('Dismiss'),
                                              ),
                                              FilledButton(
                                                onPressed: () => _resolveReport(
                                                    id, 'hide_target'),
                                                style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.red),
                                                child: const Text('Hide'),
                                              ),
                                            ],
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
      ),
    );
  }
}
