import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../widgets/feed_composer_widgets.dart';
import '../widgets/installment_post_fields.dart';

class FacebookPostDraft {
  const FacebookPostDraft({
    required this.title,
    this.content,
    this.installmentAmounts,
    this.mediaFile,
    this.thumbnailFile,
    this.sizeSummary,
  });

  final String title;
  final String? content;
  final Map<String, String>? installmentAmounts;
  final File? mediaFile;
  final File? thumbnailFile;
  final String? sizeSummary;
}

class _PostBgPreset {
  const _PostBgPreset({
    required this.name,
    required this.colors,
  });

  final String name;
  final List<Color> colors;
}

/// Full-screen Facebook-style "New post" composer matching native mobile UX:
/// top `X | New post | Post`, author + pills, borderless "What's on your mind?"
/// or colored Aa status canvas, edge-to-edge photo/video preview with
/// `+ Add media` / edit / delete overlay, and keyboard-aware bottom action dock.
class FacebookCreatePostScreen extends StatefulWidget {
  const FacebookCreatePostScreen({
    super.key,
    required this.authorName,
    this.canPostInstallments = false,
    this.initialImageSource,
    this.initialPickVideo = false,
    this.startInstallment = false,
  });

  final String authorName;
  final bool canPostInstallments;
  final ImageSource? initialImageSource;
  final bool initialPickVideo;
  final bool startInstallment;

  @override
  State<FacebookCreatePostScreen> createState() =>
      _FacebookCreatePostScreenState();
}

class _FacebookCreatePostScreenState extends State<FacebookCreatePostScreen> {
  static const _bgPresets = <_PostBgPreset>[
    _PostBgPreset(name: 'Plain', colors: [Colors.white, Colors.white]),
    _PostBgPreset(
      name: 'Dawn',
      colors: [Color(0xFFB5C7C4), Color(0xFFD9CDB8)],
    ),
    _PostBgPreset(
      name: 'Facebook',
      colors: [Color(0xFF1877F2), Color(0xFF0E4FA8)],
    ),
    _PostBgPreset(
      name: 'Sunset',
      colors: [Color(0xFFEC4899), Color(0xFFF59E0B)],
    ),
    _PostBgPreset(
      name: 'Emerald',
      colors: [Color(0xFF059669), Color(0xFF10B981)],
    ),
    _PostBgPreset(
      name: 'Violet',
      colors: [Color(0xFF6D28D9), Color(0xFF9333EA)],
    ),
    _PostBgPreset(
      name: 'Night',
      colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
    ),
  ];

  final _bodyCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _picker = ImagePicker();
  final Map<String, String> _installmentValues = <String, String>{};

  late bool _isInstallment;
  bool _showCustomTitle = false;
  bool _showBgStrip = false;
  int _selectedBgIndex = 0;

  File? _mediaFile;
  File? _thumbnailFile;
  bool _isVideo = false;
  String? _sizeSummary;
  bool _preparingMedia = false;

  @override
  void initState() {
    super.initState();
    _isInstallment = widget.startInstallment && widget.canPostInstallments;
    _bodyCtrl.addListener(_onTextChanged);
    _titleCtrl.addListener(_onTextChanged);

    if (widget.initialImageSource != null || widget.initialPickVideo) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _pickMedia(
          widget.initialImageSource ?? ImageSource.gallery,
          isVideo: widget.initialPickVideo,
        );
      });
    }
  }

  @override
  void dispose() {
    _bodyCtrl.removeListener(_onTextChanged);
    _titleCtrl.removeListener(_onTextChanged);
    _bodyCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openInstallmentCalculator() async {
    final result = await showInstallmentCaptionCalculatorSheet(
      context,
      initialTitle: _titleCtrl.text.trim(),
      initialPrice: _installmentValues['price'] ?? '',
      allowInstallmentPost: widget.canPostInstallments,
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.title.isNotEmpty) {
        _titleCtrl.text = result.title;
        _showCustomTitle = true;
      }
      if (result.useInstallmentPost && widget.canPostInstallments) {
        _isInstallment = true;
        _selectedBgIndex = 0;
        _installmentValues
          ..clear()
          ..addAll(result.amounts);
      } else {
        _isInstallment = false;
        _selectedBgIndex = 0;
        _bodyCtrl.text = result.caption;
      }
    });
  }

  bool get _canSubmit {
    if (_preparingMedia) return false;
    if (_isInstallment) {
      return _titleCtrl.text.trim().isNotEmpty &&
          InstallmentPostFields.isValid(_installmentValues);
    }
    return _bodyCtrl.text.trim().isNotEmpty ||
        _titleCtrl.text.trim().isNotEmpty ||
        _mediaFile != null;
  }

  Future<void> _pickMedia(
    ImageSource source, {
    bool isVideo = false,
  }) async {
    setState(() => _preparingMedia = true);
    try {
      final prepared = await pickAndCompressFeedImage(
        picker: _picker,
        source: source,
        isVideo: isVideo,
      );
      if (!mounted || prepared == null) return;
      setState(() {
        _mediaFile = prepared.file;
        _thumbnailFile = prepared.thumbnailFile;
        _isVideo = prepared.isVideo;
        _sizeSummary = prepared.sizeComparisonText;
        _selectedBgIndex = 0;
        _showBgStrip = false;
      });
    } finally {
      if (mounted) setState(() => _preparingMedia = false);
    }
  }

  Future<void> _showAddMediaMenu() async {
    final t = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded,
                  color: Color(0xFF45BD62)),
              title: Text(t.t('photoLabel')),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia(ImageSource.gallery);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.videocam_rounded, color: Color(0xFFEF4444)),
              title: Text(t.t('videoLabel')),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia(ImageSource.gallery, isVideo: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded,
                  color: Color(0xFF1877F2)),
              title: Text(t.t('cameraLabel')),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final t = AppLocalizations.of(context);
    if (_isInstallment) {
      if (_titleCtrl.text.trim().isEmpty) {
        AppSnackBar.showError(context, t.t('titleRequired'));
        return;
      }
      if (!InstallmentPostFields.isValid(_installmentValues)) {
        AppSnackBar.showError(context, t.t('installmentAmountsInvalid'));
        return;
      }
    } else if (!_canSubmit) {
      AppSnackBar.showError(context, t.t('titleRequired'));
      return;
    }

    final bodyText = _bodyCtrl.text.trim();
    final explicitTitle = _titleCtrl.text.trim();
    String resolvedTitle = explicitTitle;
    if (resolvedTitle.isEmpty) {
      if (bodyText.isNotEmpty) {
        final firstLine = bodyText.split('\n').first.trim();
        resolvedTitle =
            firstLine.length > 80 ? '${firstLine.substring(0, 80)}...' : firstLine;
      } else if (_isVideo) {
        resolvedTitle = t.t('videoLabel');
      } else {
        resolvedTitle = t.t('photoLabel');
      }
    }

    Navigator.of(context).pop(
      FacebookPostDraft(
        title: resolvedTitle,
        content: _isInstallment ? null : (bodyText.isEmpty ? null : bodyText),
        installmentAmounts:
            _isInstallment ? Map<String, String>.of(_installmentValues) : null,
        mediaFile: _mediaFile,
        thumbnailFile: _thumbnailFile,
        sizeSummary: _sizeSummary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hasColorBg = _selectedBgIndex > 0 && _mediaFile == null && !_isInstallment;
    final activePreset = _bgPresets[_selectedBgIndex];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Color(0xFF1C1E21)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: Text(
          t.t('newPostTitle'),
          style: const TextStyle(
            fontSize: 17.5,
            fontWeight: FontWeight.w800,
            color: Color(0xFF1C1E21),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _canSubmit
                    ? const Color(0xFF1877F2)
                    : const Color(0xFFE4E6EB),
                foregroundColor:
                    _canSubmit ? Colors.white : const Color(0xFF8A8D91),
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _canSubmit ? _submit : null,
              child: Text(
                t.t('postButtonLabel'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const Divider(height: 1, color: Color(0xFFE4E6EB)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: const Color(0xFFE7F3FF),
                            child: Text(
                              safeInitial(widget.authorName, fallback: 'U'),
                              style: const TextStyle(
                                color: Color(0xFF1877F2),
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              widget.authorName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1C1E21),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _MetaPill(
                              icon: Icons.public,
                              label: t.t('publicAudience'),
                            ),
                            const SizedBox(width: 8),
                            _MetaPill(
                              icon: Icons.title_rounded,
                              label: t.t('postTitleLabel'),
                              selected: _showCustomTitle || _isInstallment,
                              onTap: () => setState(
                                () => _showCustomTitle = !_showCustomTitle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _MetaPill(
                              icon: Icons.calculate_outlined,
                              label: t.t('calcInstallmentLabel'),
                              selected: false,
                              onTap: _openInstallmentCalculator,
                            ),
                            if (widget.canPostInstallments) ...[
                              const SizedBox(width: 8),
                              _MetaPill(
                                icon: Icons.payments_outlined,
                                label: t.t('installmentPost'),
                                selected: _isInstallment,
                                onTap: () => setState(() {
                                  _isInstallment = !_isInstallment;
                                  if (_isInstallment) _selectedBgIndex = 0;
                                }),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_showCustomTitle || _isInstallment)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: TextField(
                      controller: _titleCtrl,
                      decoration: InputDecoration(
                        labelText: t.t('postTitleLabel'),
                        hintText: t.t('postTitleHint'),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                if (_isInstallment)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: InstallmentPostFields(
                      values: _installmentValues,
                      onChanged: (name, value) => setState(
                        () => _installmentValues[name] = value,
                      ),
                    ),
                  )
                else if (hasColorBg)
                  Container(
                    height: 270,
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: activePreset.colors,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: TextField(
                      controller: _bodyCtrl,
                      maxLines: null,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: t.t('whatsOnYourMind'),
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _bodyCtrl,
                            maxLines: null,
                            minLines: _mediaFile != null ? 2 : 5,
                            style: TextStyle(
                              fontSize: _mediaFile != null ? 17 : 21,
                              color: const Color(0xFF1C1E21),
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: t.t('whatsOnYourMind'),
                              hintStyle: TextStyle(
                                color: const Color(0xFF8A8D91),
                                fontSize: _mediaFile != null ? 17 : 21,
                              ),
                            ),
                          ),
                        ),
                        if (_mediaFile == null)
                          IconButton(
                            tooltip: t.t('backgroundLabel'),
                            onPressed: () =>
                                setState(() => _showBgStrip = !_showBgStrip),
                            icon: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF1877F2),
                                    Color(0xFFEC4899),
                                    Color(0xFFF59E0B),
                                  ],
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Aa',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_showBgStrip && _mediaFile == null && !_isInstallment)
                  SizedBox(
                    height: 46,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _bgPresets.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final preset = _bgPresets[idx];
                        final selected = idx == _selectedBgIndex;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedBgIndex = idx),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: LinearGradient(colors: preset.colors),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF1877F2)
                                    : const Color(0xFFD0D5DD),
                                width: selected ? 2.5 : 1,
                              ),
                            ),
                            child: idx == 0
                                ? const Icon(Icons.block,
                                    size: 18, color: Color(0xFF65676B))
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                if (_preparingMedia)
                  Container(
                    height: 220,
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    color: const Color(0xFFF0F2F5),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(strokeWidth: 2.5),
                        const SizedBox(height: 10),
                        Text(
                          t.t('compressingPhoto'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF65676B),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_mediaFile != null)
                  _ComposerMediaCard(
                    mediaFile: _mediaFile!,
                    thumbnailFile: _thumbnailFile,
                    isVideo: _isVideo,
                    sizeSummary: _sizeSummary,
                    addMediaLabel: t.t('addMediaLabel'),
                    onAddOrSwapMedia: _showAddMediaMenu,
                    onRemove: () => setState(() {
                      _mediaFile = null;
                      _thumbnailFile = null;
                      _isVideo = false;
                      _sizeSummary = null;
                    }),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE4E6EB)),
          if (keyboardOpen)
            SafeArea(
              top: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      tooltip: t.t('galleryLabel'),
                      onPressed: () => _pickMedia(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined,
                          color: Color(0xFF45BD62)),
                    ),
                    IconButton(
                      tooltip: t.t('videoLabel'),
                      onPressed: () =>
                          _pickMedia(ImageSource.gallery, isVideo: true),
                      icon: const Icon(Icons.videocam_outlined,
                          color: Color(0xFFEF4444)),
                    ),
                    IconButton(
                      tooltip: t.t('cameraLabel'),
                      onPressed: () => _pickMedia(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined,
                          color: Color(0xFF1877F2)),
                    ),
                    IconButton(
                      tooltip: t.t('backgroundLabel'),
                      onPressed: _mediaFile != null
                          ? null
                          : () => setState(() => _showBgStrip = !_showBgStrip),
                      icon: const Icon(Icons.color_lens_outlined,
                          color: Color(0xFF8B5CF6)),
                    ),
                    IconButton(
                      tooltip: t.t('calcInstallmentLabel'),
                      onPressed: _openInstallmentCalculator,
                      icon: const Icon(Icons.calculate_outlined,
                          color: Color(0xFF0EA5E9)),
                    ),
                    if (widget.canPostInstallments)
                      IconButton(
                        tooltip: t.t('installmentPost'),
                        onPressed: () => setState(() {
                          _isInstallment = !_isInstallment;
                          if (_isInstallment) _selectedBgIndex = 0;
                        }),
                        icon: Icon(
                          Icons.payments_outlined,
                          color: _isInstallment
                              ? const Color(0xFF1877F2)
                              : const Color(0xFFF59E0B),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 82,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      children: [
                        _BottomDockCard(
                          icon: Icons.photo_library_outlined,
                          iconColor: const Color(0xFF45BD62),
                          label: t.t('galleryLabel'),
                          onTap: () => _pickMedia(ImageSource.gallery),
                        ),
                        const SizedBox(width: 10),
                        _BottomDockCard(
                          icon: Icons.videocam_outlined,
                          iconColor: const Color(0xFFEF4444),
                          label: t.t('videoLabel'),
                          onTap: () =>
                              _pickMedia(ImageSource.gallery, isVideo: true),
                        ),
                        const SizedBox(width: 10),
                        _BottomDockCard(
                          icon: Icons.photo_camera_outlined,
                          iconColor: const Color(0xFF1877F2),
                          label: t.t('cameraLabel'),
                          onTap: () => _pickMedia(ImageSource.camera),
                        ),
                        const SizedBox(width: 10),
                        _BottomDockCard(
                          icon: Icons.auto_awesome,
                          iconColor: const Color(0xFF8B5CF6),
                          label: t.t('backgroundLabel'),
                          onTap: () => setState(() {
                            if (_mediaFile == null) {
                              _showBgStrip = true;
                              _selectedBgIndex =
                                  (_selectedBgIndex + 1) % _bgPresets.length;
                            }
                          }),
                        ),
                        const SizedBox(width: 10),
                        _BottomDockCard(
                          icon: Icons.calculate_outlined,
                          iconColor: const Color(0xFF0EA5E9),
                          label: t.t('calcInstallmentLabel'),
                          onTap: _openInstallmentCalculator,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F2F5),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.public,
                                  size: 14, color: Color(0xFF1C1E21)),
                              const SizedBox(width: 5),
                              Text(
                                t.t('publicAudience'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1C1E21),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE7F3FF) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color:
                selected ? const Color(0xFF1877F2) : const Color(0xFFD0D5DD),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected
                  ? const Color(0xFF1877F2)
                  : const Color(0xFF1C1E21),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected
                    ? const Color(0xFF1877F2)
                    : const Color(0xFF1C1E21),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerMediaCard extends StatelessWidget {
  const _ComposerMediaCard({
    required this.mediaFile,
    required this.thumbnailFile,
    required this.isVideo,
    required this.sizeSummary,
    required this.addMediaLabel,
    required this.onAddOrSwapMedia,
    required this.onRemove,
  });

  final File mediaFile;
  final File? thumbnailFile;
  final bool isVideo;
  final String? sizeSummary;
  final String addMediaLabel;
  final VoidCallback onAddOrSwapMedia;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final previewFile = isVideo ? thumbnailFile : mediaFile;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(minHeight: 240, maxHeight: 400),
      color: const Color(0xFF101828),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (previewFile != null && previewFile.existsSync())
            Image.file(
              previewFile,
              width: double.infinity,
              fit: BoxFit.cover,
            )
          else
            SizedBox(
              height: 240,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.videocam_rounded,
                      size: 46, color: Colors.white70),
                  const SizedBox(height: 8),
                  Text(
                    mediaFile.path.split('/').last,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          if (isVideo)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                size: 34,
                color: Colors.white,
              ),
            ),
          Positioned(
            top: 12,
            left: 12,
            child: InkWell(
              onTap: onAddOrSwapMedia,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_photo_alternate_outlined,
                        size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      addMediaLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: Colors.black.withValues(alpha: 0.62),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.edit_outlined,
                        size: 18, color: Colors.white),
                    onPressed: onAddOrSwapMedia,
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 17,
                  backgroundColor: Colors.black.withValues(alpha: 0.62),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 18, color: Colors.white),
                    onPressed: onRemove,
                  ),
                ),
              ],
            ),
          ),
          if (sizeSummary != null && sizeSummary!.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.66),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome,
                        size: 13, color: Color(0xFF4ADE80)),
                    const SizedBox(width: 5),
                    Text(
                      sizeSummary!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomDockCard extends StatelessWidget {
  const _BottomDockCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      elevation: 1.5,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 84,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE4E6EB)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: iconColor),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1C1E21),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
