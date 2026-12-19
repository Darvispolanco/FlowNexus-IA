import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class StoredConversation {
  const StoredConversation({required this.id, required this.title, required this.updatedAt, required this.messages});
  final String id;
  final String title;
  final DateTime updatedAt;
  final List<Map<String, String>> messages;
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'updatedAt': updatedAt.toUtc().toIso8601String(), 'messages': messages};
  factory StoredConversation.fromJson(Map<String, dynamic> json) => StoredConversation(
    id: json['id'] as String,
    title: json['title'] as String? ?? 'Nueva conversación',
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    messages: (json['messages'] as List<dynamic>? ?? const []).map((e) => Map<String, String>.from(e as Map)).toList(),
  );
}

/// Cada conversación se guarda por separado en JSON+gzip sin pérdida.
class ConversationStore {
  static const _folder = 'conversation_archive';
  Future<Directory> _dir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/$_folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }
  List<int> _pack(Object value) => gzip.encode(utf8.encode(jsonEncode(value)));
  dynamic _unpack(List<int> bytes) => jsonDecode(utf8.decode(gzip.decode(bytes)));
  Future<File> _index() async => File('${(await _dir()).path}/index.json.gz');

  Future<List<Map<String, dynamic>>> _readIndex() async {
    final file = await _index();
    if (!await file.exists()) return [];
    final value = _unpack(await file.readAsBytes());
    if (value is! List) throw const FormatException('Índice de memoria no válido.');
    return value.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
  Future<void> _writeIndex(List<Map<String, dynamic>> entries) async {
    final file = await _index();
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(_pack(entries), flush: true);
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
  }
  Future<List<StoredConversation>> list() async {
    final result = <StoredConversation>[];
    for (final entry in await _readIndex()) {
      final id = entry['id'] as String?;
      if (id == null) continue;
      try { final item = await load(id); if (item != null) result.add(item); }
      on FormatException { /* conservar archivos dañados para recuperación */ }
    }
    result.sort((a,b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }
  Future<StoredConversation?> load(String id) async {
    if (!_valid(id)) throw ArgumentError('ID no válido.');
    final file = File('${(await _dir()).path}/$id.json.gz');
    if (!await file.exists()) return null;
    return StoredConversation.fromJson(Map<String,dynamic>.from(_unpack(await file.readAsBytes()) as Map));
  }
  Future<void> save(StoredConversation item) async {
    if (!_valid(item.id)) throw ArgumentError('ID no válido.');
    final file = File('${(await _dir()).path}/${item.id}.json.gz');
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(_pack(item.toJson()), flush: true);
    StoredConversation.fromJson(Map<String,dynamic>.from(_unpack(await temp.readAsBytes()) as Map));
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
    final entries = await _readIndex();
    entries.removeWhere((e) => e['id'] == item.id);
    entries.add({'id':item.id,'title':item.title,'updatedAt':item.updatedAt.toUtc().toIso8601String()});
    await _writeIndex(entries);
  }
  Future<void> delete(String id) async {
    if (!_valid(id)) throw ArgumentError('ID no válido.');
    final file = File('${(await _dir()).path}/$id.json.gz');
    if (await file.exists()) await file.delete();
    final entries = await _readIndex();
    entries.removeWhere((e) => e['id'] == id);
    await _writeIndex(entries);
  }
  Future<String> exportText(String id) async {
    final item = await load(id);
    if (item == null) throw StateError('Conversación inexistente.');
    final out = StringBuffer('# ${item.title}\\n\\n');
    for (final m in item.messages) {
      out.writeln('## ${m['role'] == 'user' ? 'Usuario' : 'FlowNexus'}\\n${m['text'] ?? ''}\\n');
    }
    return out.toString();
  }
  Future<int> compressedBytes() async {
    var total=0;
    await for (final f in (await _dir()).list()) { if (f is File && f.path.endsWith('.gz')) total += await f.length(); }
    return total;
  }
  bool _valid(String id) => RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id);
}
