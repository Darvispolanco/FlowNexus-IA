import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LocalBrain {
  final LlamaController _controller = LlamaController();
  bool _loaded = false;
  String? _modelPath;
  bool get isLoaded => _loaded;
  String? get modelPath => _modelPath;

  Future<Directory> _modelDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/models');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Sustituye un archivo sin borrar el modelo anterior si falla el renombrado.
  Future<void> _replaceFileSafely(File temporary, File target) async {
    final backup = File('${target.path}.previous');
    if (await backup.exists()) await backup.delete();
    final hadTarget = await target.exists();
    if (hadTarget) await target.rename(backup.path);
    try {
      await temporary.rename(target.path);
      if (await backup.exists()) await backup.delete();
    } catch (_) {
      if (await target.exists()) await target.delete();
      if (hadTarget && await backup.exists()) await backup.rename(target.path);
      rethrow;
    }
  }

  Future<bool> _isGguf(File file) async {
    if (!await file.exists() || await file.length() < 4) return false;
    final handle = await file.open();
    try {
      final magic = await handle.read(4);
      return String.fromCharCodes(magic) == 'GGUF';
    } finally {
      await handle.close();
    }
  }

  Future<String?> loadSavedModel() async {
    final files = (await _modelDir()).listSync().whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.gguf')).toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    for (final file in files) {
      if (!await _isGguf(file)) continue;
      await loadModel(file.path);
      return file.path;
    }
    return null;
  }

  /// Carga el GGUF que el workflow de release incorpora al APK.
  /// Si la compilación no incluye el recurso, devuelve null y conserva la importación manual.
  Future<String?> loadBundledModel() async {
    if (!Platform.isAndroid) return null;
    ByteData data;
    try {
      data = await rootBundle.load('assets/models/flownexus-neural.gguf');
    } on FlutterError {
      return null;
    }
    final directory = await _modelDir();
    final target = File('${directory.path}/flownexus-neural.gguf');
    if (await target.exists() && await target.length() == data.lengthInBytes) {
      if (await _isGguf(target)) {
        await loadModel(target.path);
        return target.path;
      }
    }
    final temporary = File('${target.path}.installing');
    try {
      await temporary.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      if (await temporary.length() != data.lengthInBytes || !await _isGguf(temporary)) {
        throw const FormatException('El modelo incluido en el APK está incompleto o no es GGUF.');
      }
      await _replaceFileSafely(temporary, target);
      await loadModel(target.path);
      return target.path;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<String> importModel() async {
    // Android FilePicker puede rechazar el filtro por extensión en algunos
    // proveedores de documentos. Abrimos el selector general y validamos
    // después el nombre y la cabecera GGUF antes de copiar o cargar el archivo.
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    if (picked == null || picked.files.single.path == null) {
      throw StateError('No se seleccionó un modelo.');
    }

    final source = File(picked.files.single.path!);
    if (!await _isGguf(source)) {
      throw const FormatException('El archivo seleccionado no contiene la cabecera GGUF válida.');
    }

    final target = File('${(await _modelDir()).path}/${source.uri.pathSegments.last}');
    if (source.path != target.path) {
      final temporary = File('${target.path}.importing');
      if (await temporary.exists()) await temporary.delete();
      try {
        await source.copy(temporary.path);
        if (await temporary.length() != await source.length() || !await _isGguf(temporary)) {
          throw const FormatException('La copia del modelo no superó la verificación.');
        }
        // El modelo anterior solo se sustituye cuando la nueva copia está completa.
        await _replaceFileSafely(temporary, target);
      } catch (_) {
        if (await temporary.exists()) await temporary.delete();
        rethrow;
      }
    }

    await loadModel(target.path);
    return target.path;
  }

  Future<void> loadModel(String path) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Motor local disponible en Android.');
    }
    final file = File(path);
    if (!await _isGguf(file)) {
      throw ArgumentError('Modelo GGUF no válido o incompleto.');
    }
    if (_loaded) {
      await _controller.dispose();
      _loaded = false;
      _modelPath = null;
    }

    final gpu = await _controller.detectGpu();
    final freeMb = gpu.freeRamBytes ~/ (1024 * 1024);
    final context = freeMb < 1200 ? 1024 : (freeMb < 2200 ? 2048 : 3072);
    final layers = gpu.vulkanSupported && freeMb >= 2500 ? gpu.recommendedGpuLayers : 0;
    await _controller.loadModel(
      modelPath: file.path,
      threads: Platform.numberOfProcessors.clamp(2, 4).toInt(),
      contextSize: context,
      gpuLayers: layers,
    );
    _modelPath = file.path;
    _loaded = true;
  }

  /// Limita el contexto para evitar que llama.cpp rechace el prompt
  /// cuando el historial y los resultados de investigación exceden la ventana.
  List<Map<String, String>> _fitPrompt(List<Map<String, String>> history) {
    final valid = history.where((m) {
      final role = m['role'];
      return const {'system', 'user', 'assistant'}.contains(role) &&
          (m['text'] ?? '').trim().isNotEmpty;
    }).toList();

    // Reserva espacio para la pregunta actual antes de añadir contexto externo.
    final system = valid.where((m) => m['role'] == 'system').toList();
    final turns = valid.where((m) => m['role'] != 'system').toList();
    if (turns.isEmpty) return <Map<String, String>>[];
    final latest = turns.last;
    const totalBudget = 1800;
    String clip(String value, int limit) {
      final chars = value.trim().runes.toList();
      if (chars.length <= limit) return value.trim();
      return String.fromCharCodes(chars.take(limit));
    }
    final current = clip(latest['text'] ?? '', 900);
    var remaining = totalBudget - current.length;
    final result = <Map<String, String>>[];
    for (final item in system) {
      if (remaining <= 0) break;
      final value = clip(item['text'] ?? '', remaining < 650 ? remaining : 650);
      if (value.isNotEmpty) result.add({'role': 'system', 'text': value});
      remaining -= value.length;
    }
    final previous = <Map<String, String>>[];
    for (final item in turns.reversed.skip(1)) {
      if (remaining <= 0 || previous.length >= 4) break;
      final value = clip(item['text'] ?? '', remaining < 350 ? remaining : 350);
      if (value.isNotEmpty) previous.insert(0, {'role': item['role']!, 'text': value});
      remaining -= value.length;
    }
    result.addAll(previous);
    result.add({'role': latest['role']!, 'text': current});
    return result;
  }

  Stream<String> answer(List<Map<String, String>> history) {
    if (!_loaded) throw StateError('Carga primero un modelo GGUF local.');
    final messages = _fitPrompt(history).map((m) => ChatMessage(
      role: m['role']!,
      content: m['text']!,
    )).toList();
    if (messages.isEmpty || !messages.any((m) => m.role == 'user')) {
      throw ArgumentError('El prompt no contiene un mensaje de usuario válido.');
    }
    // SmolLM2-Instruct utiliza ChatML. No depender de la autodetección:
    // el archivo se renombra al integrarlo en el APK y pierde su nombre original.
    return _controller.generateChat(
      messages: messages,
      template: 'chatml',
      temperature: 0.7,
      maxTokens: 128,
    );
  }

  Future<void> dispose() async {
    if (_loaded) await _controller.dispose();
    _loaded = false;
    _modelPath = null;
  }
}
