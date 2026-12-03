import 'dart:async';
import 'dart:io';

/// Lightweight localhost HTTP byte-range server so WebView video players on
/// Android and iOS can seek and play downloaded local files offline without
/// `file://` origin restrictions.
class LocalOfflineVideoServer {
  HttpServer? _server;
  String? _servedPath;
  int _port = 0;

  bool get isRunning => _server != null && _port > 0;

  Future<String?> urlForFile(String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) return null;

    if (_server == null) {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _port = _server!.port;
      _server!.listen(_handleRequest);
    }
    _servedPath = filePath;

    final ext = _extensionFor(filePath);
    return 'http://127.0.0.1:$_port/video$ext?ts=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> close() async {
    _servedPath = null;
    final srv = _server;
    _server = null;
    _port = 0;
    if (srv != null) {
      await srv.close(force: true);
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final path = _servedPath;
    if (path == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final file = File(path);
    if (!file.existsSync()) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final length = await file.length();
    final contentType = _mimeFor(path);
    request.response.headers.set('Accept-Ranges', 'bytes');
    request.response.headers.set('Content-Type', contentType);
    request.response.headers.set('Cache-Control', 'no-store');

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    int start = 0;
    int end = length - 1;
    bool isRange = false;

    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final spec = rangeHeader.substring(6).split(',').first.trim();
      final parts = spec.split('-');
      if (parts.length == 2) {
        final s = int.tryParse(parts[0].trim());
        final e = int.tryParse(parts[1].trim());
        if (s != null) {
          start = s.clamp(0, length > 0 ? length - 1 : 0);
          end = e != null ? e.clamp(start, length - 1) : (length - 1);
          isRange = true;
        } else if (e != null && length > 0) {
          final suffixLen = e.clamp(1, length);
          start = length - suffixLen;
          end = length - 1;
          isRange = true;
        }
      }
    }

    final chunkLen = length == 0 ? 0 : (end - start + 1);
    request.response.statusCode =
        isRange ? HttpStatus.partialContent : HttpStatus.ok;
    if (isRange && length > 0) {
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/$length',
      );
    }
    request.response.contentLength = chunkLen;

    if (request.method != 'HEAD' && chunkLen > 0) {
      await request.response.addStream(file.openRead(start, end + 1));
    }
    await request.response.close();
  }

  static String _extensionFor(String path) {
    final lower = path.toLowerCase();
    for (final ext in const ['.mp4', '.m4v', '.mov', '.webm']) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.mp4';
  }

  static String _mimeFor(String path) {
    switch (_extensionFor(path)) {
      case '.mov':
        return 'video/quicktime';
      case '.webm':
        return 'video/webm';
      case '.m4v':
        return 'video/x-m4v';
      default:
        return 'video/mp4';
    }
  }
}
