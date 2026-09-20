import '../../../../core/utils/parsers.dart';

class ChatFileModel {
  const ChatFileModel({
    required this.id,
    required this.url,
    required this.name,
    required this.mime,
    required this.size,
    required this.extension,
  });

  final int id;
  final String url;
  final String name;
  final String mime;
  final int size;
  final String extension;

  ChatFileModel copyWith({
    int? id,
    String? url,
    String? name,
    String? mime,
    int? size,
    String? extension,
  }) {
    return ChatFileModel(
      id: id ?? this.id,
      url: url ?? this.url,
      name: name ?? this.name,
      mime: mime ?? this.mime,
      size: size ?? this.size,
      extension: extension ?? this.extension,
    );
  }

  String get sizeLabel {
    if (size <= 0) return '';
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (size >= gb) return '${(size / gb).toStringAsFixed(1)} GB';
    if (size >= mb) return '${(size / mb).toStringAsFixed(1)} MB';
    if (size >= kb) return '${(size / kb).toStringAsFixed(0)} KB';
    return '$size B';
  }

  factory ChatFileModel.fromJson(dynamic json) {
    final map = parseMap(json);
    final name = parseString(map['name']);
    final url = parseString(map['url']);
    final ext = parseString(map['extension']);
    final derived = () {
      if (ext.trim().isNotEmpty) return ext.trim();
      final base = name.trim().isNotEmpty
          ? name.trim()
          : url.split('?').first.split('/').last;
      final idx = base.lastIndexOf('.');
      if (idx <= 0 || idx == base.length - 1) return '';
      return base.substring(idx + 1).toLowerCase();
    }();
    return ChatFileModel(
      id: parseInt(map['id']),
      url: url,
      name: name,
      mime: parseString(map['mime']),
      size: parseInt(map['size']),
      extension: derived,
    );
  }
}
