import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../providers/feed_provider.dart';

const _adBlockHosts = <String>{
  'doubleclick.net',
  'googlesyndication.com',
  'googleadservices.com',
  'adservice.google.com',
  'pagead2.googlesyndication.com',
  'popads.net',
  'popcash.net',
  'propellerads.com',
  'adsterra.com',
  'highrevenuegate.com',
  'effectivegatecpm.com',
  'topcreativeformat.com',
  'monetag.com',
  'outbrain.com',
  'taboola.com',
  'mgid.com',
  'exoclick.com',
  'onclickalgo.com',
  'tsyndicate.com',
  'revcontent.com',
  'trafficjunky.net',
  'adf.ly',
  'shorte.st',
};

const _allowedDownloaderHosts = <String>{
  'fdown.net',
  'www.fdown.net',
  'fbdown.net',
  'www.fbdown.net',
  'challenges.cloudflare.com',
  'hcaptcha.com',
  'newassets.hcaptcha.com',
};

/// Returns true when [rawUrl] points to a downloadable video asset rather than
/// a normal HTML webpage so the in-app WebView can hand it to [FeedProvider].
bool isDownloadableWebVideoUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return false;

  final lowerPath = uri.path.toLowerCase();
  if (lowerPath.endsWith('.mp4') ||
      lowerPath.endsWith('.m4v') ||
      lowerPath.endsWith('.mov') ||
      lowerPath.endsWith('.webm')) {
    return true;
  }

  final mime = (uri.queryParameters['mime'] ?? '').toLowerCase();
  if (mime.startsWith('video/')) return true;

  final host = uri.host.toLowerCase();
  if (host.contains('fbcdn.net') &&
      (uri.queryParameters['dl'] == '1' ||
          lowerPath.contains('.mp4') ||
          trimmed.toLowerCase().contains('video'))) {
    return true;
  }
  return false;
}

/// Decides whether top-level navigation in the Web Downloader should be allowed,
/// blocked as an ad/popup redirect, or intercepted as a video download.
bool isBlockedAdNavigation(String rawUrl) {
  if (isDownloadableWebVideoUrl(rawUrl)) return false;
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return true;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return true;

  final host = uri.host.toLowerCase();
  for (final adHost in _adBlockHosts) {
    if (host == adHost || host.endsWith('.$adHost')) {
      return true;
    }
  }
  for (final allowed in _allowedDownloaderHosts) {
    if (host == allowed || host.endsWith('.$allowed')) {
      return false;
    }
  }
  // Keep top-level browsing locked to fdown/fbdown so popup ad redirects cannot hijack clicks.
  return true;
}

/// Full embedded WebView browser preloaded with `https://fdown.net/` that
/// blocks popup/banner ads and intercepts MP4 links straight to device & Gallery.
class WebDownloaderView extends StatefulWidget {
  const WebDownloaderView({
    super.key,
    this.initialUrl = 'https://fdown.net/',
    this.targetPlaylistId,
    this.onDownloaded,
  });

  final String initialUrl;
  final int? targetPlaylistId;
  final VoidCallback? onDownloaded;

  @override
  State<WebDownloaderView> createState() => _WebDownloaderViewState();
}

class _WebDownloaderViewState extends State<WebDownloaderView> {
  late final WebViewController _controller;
  int _pageProgress = 0;
  int _blockedAdsCount = 0;
  bool _savingDownload = false;
  bool _formOnlyMode = true;

  static const _adFilterJs = '''
    (function() {
      if (!document.getElementById('ky-ad-css')) {
        var style = document.createElement('style');
        style.id = 'ky-ad-css';
        style.textContent = [
          'ins.adsbygoogle',
          '.adsbygoogle',
          '[id^="google_ads"]',
          '[id*="ad-banner"]',
          '[class*="ad-banner"]',
          '[class*="adsbox"]',
          '[class*="popup-ad"]',
          'iframe[src*="doubleclick"]',
          'iframe[src*="googlesyndication"]',
          'iframe[src*="adsterra"]',
          'iframe[src*="popads"]'
        ].join(',') + ' { display: none !important; visibility: hidden !important; height: 0 !important; }';
        (document.head || document.documentElement).appendChild(style);
      }
      window.open = function() { return null; };
    })();
  ''';

  static const _formFocusJs = '''
    (function() {
      var hasChallenge = !!document.querySelector('#challenge-form, #cf-wrapper, .cf-turnstile, iframe[src*="challenges.cloudflare.com"], iframe[src*="captcha"]');
      if (hasChallenge) return;

      if (!document.getElementById('ky-form-css')) {
        var st = document.createElement('style');
        st.id = 'ky-form-css';
        st.textContent = [
          'header, nav, footer, .navbar, .footer, aside, .share-buttons, .social-share { display: none !important; }',
          'body { background: #F6F7FB !important; padding: 12px 8px !important; margin: 0 !important; }'
        ].join(' ');
        (document.head || document.documentElement).appendChild(st);
      }

      var target = document.querySelector('#sdlink, #hdlink, a[href*=".mp4"], a[href*="fbcdn.net"], video, form input[type="text"], form input[type="url"], form input[name="URLz"]');
      if (!target) return;

      var blocks = document.querySelectorAll('section, article, .well, .container > .row, main > div');
      for (var i = 0; i < blocks.length; i++) {
        var b = blocks[i];
        var keep = b.querySelector('form, input, video, #sdlink, #hdlink, a[href*=".mp4"], a[href*="fbcdn.net"], .cf-turnstile');
        if (!keep) {
          b.style.display = 'none';
        }
      }
    })();
  ''';

  void _applyPageCleanup() {
    _controller.runJavaScript(_adFilterJs).catchError((_) {});
    if (_formOnlyMode) {
      _controller.runJavaScript(_formFocusJs).catchError((_) {});
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _pageProgress = p);
          },
          onPageFinished: (_) => _applyPageCleanup(),
          onNavigationRequest: (request) {
            if (isDownloadableWebVideoUrl(request.url)) {
              _interceptVideoDownload(request.url);
              return NavigationDecision.prevent;
            }
            if (isBlockedAdNavigation(request.url)) {
              if (mounted) {
                setState(() => _blockedAdsCount += 1);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));
  }

  Future<void> _interceptVideoDownload(String url) async {
    if (_savingDownload || !mounted) return;
    final t = AppLocalizations.of(context);
    final feed = context.read<FeedProvider>();
    setState(() => _savingDownload = true);
    try {
      final playlist = await feed.quickSaveVideoLink(
        url,
        targetPlaylistId: widget.targetPlaylistId,
        defaultPlaylistTitle: t.t('defaultPlaylistTitle'),
        ownerName: t.t('myDevice'),
      );
      if (!mounted) return;
      final savedItem = playlist.items.isNotEmpty ? playlist.items.last : null;
      final savedPath = savedItem?.localFilePath;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF067647),
          content: Text(t.t('videoDownloadedSuccess')),
          action: (savedPath != null && File(savedPath).existsSync())
              ? SnackBarAction(
                  textColor: Colors.white,
                  label: t.t('openDownloadedVideo'),
                  onPressed: () => OpenFilex.open(savedPath),
                )
              : null,
        ),
      );
      widget.onDownloaded?.call();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _savingDownload = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final feed = context.watch<FeedProvider>();
    final dlProgress = feed.downloadProgress;

    return Column(
      children: [
        Container(
          color: const Color(0xFFF8FAFC),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              IconButton(
                tooltip: t.t('previousVideo'),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  if (await _controller.canGoBack()) await _controller.goBack();
                },
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
              ),
              IconButton(
                tooltip: t.t('retry'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _controller.reload(),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
              Expanded(
                child: Text(
                  t.t('webDownloaderHint'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF475467),
                  ),
                ),
              ),
              if (_blockedAdsCount > 0)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.shield_outlined,
                          size: 13, color: Color(0xFF067647)),
                      const SizedBox(width: 3),
                      Text(
                        '${t.t('adsBlockedLabel')}: $_blockedAdsCount',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF067647),
                        ),
                      ),
                    ],
                  ),
                ),
              IconButton(
                tooltip: _formOnlyMode
                    ? t.t('fullPageLabel')
                    : t.t('formOnlyLabel'),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() => _formOnlyMode = !_formOnlyMode);
                  _controller.reload();
                },
                icon: Icon(
                  _formOnlyMode
                      ? Icons.crop_free_rounded
                      : Icons.view_agenda_outlined,
                  size: 19,
                ),
              ),
              IconButton(
                tooltip: t.t('openInBrowser'),
                visualDensity: VisualDensity.compact,
                onPressed: () => launchUrl(
                  Uri.parse(widget.initialUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 19),
              ),
            ],
          ),
        ),
        if (_pageProgress < 100)
          LinearProgressIndicator(
            value: _pageProgress / 100.0,
            minHeight: 3,
          ),
        if (_savingDownload || dlProgress != null)
          Container(
            color: const Color(0xFFE7F3FF),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.downloading_rounded,
                        size: 16, color: Color(0xFF1877F2)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.t('downloadingToDevice'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1877F2),
                        ),
                      ),
                    ),
                    if (dlProgress != null && dlProgress >= 0)
                      Text(
                        '${(dlProgress * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1877F2),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: (dlProgress == null || dlProgress < 0)
                      ? null
                      : dlProgress,
                  minHeight: 5,
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    );
  }
}

/// Pushed standalone route for the Web Downloader.
class WebDownloaderScreen extends StatelessWidget {
  const WebDownloaderScreen({
    super.key,
    this.initialUrl = 'https://fdown.net/',
    this.targetPlaylistId,
  });

  final String initialUrl;
  final int? targetPlaylistId;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          t.t('webDownloaderTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ),
      body: WebDownloaderView(
        initialUrl: initialUrl,
        targetPlaylistId: targetPlaylistId,
      ),
    );
  }
}
