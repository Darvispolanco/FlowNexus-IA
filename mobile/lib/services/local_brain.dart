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
  int _contextSize = 1024;
  bool get isLoaded => _loaded;
  String? get modelPath => _modelPath;
  int get contextCharacterBudget => (_contextSize * 0.45).floor().clamp(256, 1200).toInt();
  int get inputChunkCharacters => (_contextSize * 0.38).floor().clamp(400, 1400).toInt();

  List<String> _splitLongText(String input, int maxCharacters) {
    final text = input.trim();
    if (text.isEmpty) return const [];
    if (text.length <= maxCharacters) return [text];
    const overlap = 96;
    final chunks = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = (start + maxCharacters).clamp(0, text.length).toInt();
      if (end < text.length) {
        final window = text.substring(start, end);
        final paragraph = window.lastIndexOf('\n\n');
        final sentence = window.lastIndexOf(RegExp(r'[.!?;]\s'));
        final whitespace = window.lastIndexOf(RegExp(r'\s'));
        final boundary = [paragraph, sentence, whitespace].reduce((a, b) => a > b ? a : b);
        if (boundary > maxCharacters ~/ 2) end = start + boundary + 1;
      }
      final part = text.substring(start, end).trim();
      if (part.isNotEmpty) chunks.add(part);
      if (end >= text.length) break;
      start = (end - overlap).clamp(start + 1, text.length).toInt();
    }
    return chunks;
  }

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
    _contextSize = context;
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

  /// Conserva íntegra la consulta actual y prioriza el contexto reciente dentro
  /// de la ventana real del modelo. El archivo histórico nunca se modifica.
  List<Map<String, String>> _fitPrompt(List<Map<String, String>> history) {
    final valid = history.where((m) {
      final role = m['role'];
      return const {'system', 'user', 'assistant'}.contains(role) &&
          (m['text'] ?? '').trim().isNotEmpty;
    }).toList();
    final system = valid.where((m) => m['role'] == 'system').toList();
    final turns = valid.where((m) => m['role'] != 'system').toList();
    if (turns.isEmpty) return <Map<String, String>>[];

    // Estimación conservadora: ~2 caracteres por token, reservando espacio
    // para que el motor genere la respuesta sin agotar la ventana de contexto.
    final promptBudget = _contextSize;
    final latest = turns.last;
    final result = <Map<String, String>>[];
    var used = 0;

    final systemText = system.map((item) => item['text']!.trim())
        .where((value) => value.isNotEmpty)
        .join('\n\n');
    final systemBudget = (promptBudget * 0.45).floor();
    if (systemText.isNotEmpty && systemBudget > 0) {
      final value = systemText.length <= systemBudget
          ? systemText
          : systemText.substring(systemText.length - systemBudget);
      result.add({'role': 'system', 'text': value});
      used = value.length;
    }

    // La consulta actual nunca se recorta. Si por sí sola excede la ventana
    // física, el motor lo reportará; el historial persistido permanece íntegro.
    final previous = <Map<String, String>>[];
    for (final item in turns.reversed.skip(1)) {
      final text = item['text']!.trim();
      if (text.isEmpty) continue;
      final cost = text.length;
      if (used + cost + latest['text']!.length > promptBudget) break;
      previous.insert(0, {'role': item['role']!, 'text': text});
      used += cost;
    }
    result.addAll(previous);
    result.add({'role': latest['role']!, 'text': latest['text']!.trim()});
    return result;
  }

  /// Procesa entradas que exceden la ventana mediante resumen por fragmentos
  /// y síntesis jerárquica. El texto original nunca se altera ni se descarta.
  Stream<String> answer(List<Map<String, String>> history) async* {
    final userIndex = history.lastIndexWhere((item) => item['role'] == 'user');
    if (userIndex < 0) throw ArgumentError('No hay una consulta de usuario.');
    final question = history[userIndex]['text'] ?? '';
    if (question.length <= inputChunkCharacters) {
      yield* _answerStandard(history);
      return;
    }

    final chunks = _splitLongText(question, inputChunkCharacters);
    final base = history
        .where((item) => item['role'] != 'user' || item['text'] != question)
        .where((item) => (item['text'] ?? '').trim().isNotEmpty)
        .toList();
    final notes = <String>[];

    for (var i = 0; i < chunks.length; i++) {
      final prompt = [
        ...base,
        {
          'role': 'system',
          'text': 'Analiza únicamente esta parte de una consulta o documento extenso. Extrae hechos, argumentos, nombres, fechas, cifras, requisitos, preguntas y relaciones importantes. Conserva matices y contradicciones. No inventes información. Devuelve notas estructuradas y concisas; todavía no redactes la respuesta final.',
        },
        {
          'role': 'user',
          'text': 'PARTE ${i + 1} DE ${chunks.length}:\n${chunks[i]}',
        },
      ];
      final note = StringBuffer();
      await for (final token in _answerStandard(prompt, tokenLimit: 80)) {
        note.write(token);
      }
      if (note.toString().trim().isNotEmpty) {
        notes.add('Parte ${i + 1}: ${note.toString().trim()}');
      }
    }

    var level = notes;
    var reductionPass = 0;
    while (level.join('\n\n').length > inputChunkCharacters &&
        level.length > 1 && reductionPass < 8) {
      final reduced = <String>[];
      for (var i = 0; i < level.length; i += 2) {
        final group = level.skip(i).take(2).join('\n\n');
        final prompt = [
          {
            'role': 'system',
            'text': 'Resume estas notas de dos fragmentos del mismo documento en una síntesis compacta. Conserva nombres, cifras, fechas, requisitos, contradicciones y conclusiones importantes. No inventes datos ni elimines condiciones relevantes.',
          },
          {'role': 'user', 'text': group},
        ];
        final summary = StringBuffer();
        await for (final token in _answerStandard(prompt, tokenLimit: 80)) {
          summary.write(token);
        }
        if (summary.toString().trim().isNotEmpty) {
          reduced.add(summary.toString().trim());
        }
      }
      if (reduced.isEmpty || reduced.length >= level.length) break;
      level = reduced;
      reductionPass++;
    }

    final finalPrompt = [
      ...base,
      {
        'role': 'system',
        'text': 'Responde la consulta original utilizando las notas de análisis de todas sus partes. Integra la información, conserva los matices y no afirmes datos ausentes. Si el material contiene contradicciones, señálalas. Redacta una respuesta completa y coherente.',
      },
      {
        'role': 'user',
        'text': 'Atiende la solicitud principal identificable en el documento completo. Integra todas las partes analizadas, conserva los matices y distingue los datos confirmados de las inferencias.\n\nNOTAS INTEGRADAS DEL DOCUMENTO COMPLETO:\n${level.join('\n\n')}',
      },
    ];
    yield* _answerStandard(finalPrompt);
  }

  /// Generación local estándar dentro de la ventana física del modelo.
  Stream<String> _answerStandard(List<Map<String, String>> history, {int? tokenLimit}) async* {
    if (!_loaded) throw StateError('Carga primero un modelo GGUF local.');
    final fitted = _fitPrompt(history);
    if (fitted.isEmpty || !fitted.any((m) => m['role'] == 'user')) {
      throw ArgumentError('El prompt no contiene un mensaje de usuario válido.');
    }

    final originalQuestion = fitted.lastWhere((m) => m['role'] == 'user')['text']!;
    var messages = fitted.map((m) => ChatMessage(
      role: m['role']!,
      content: m['text']!,
    )).toList();
    final maxTokensPerStage = (tokenLimit ?? (_contextSize ~/ 2)).clamp(64, 768).toInt();
    String? previousStage;

    while (true) {
      final stage = StringBuffer();
      await for (final token in _controller.generateChat(
        messages: messages,
        template: 'chatml',
        temperature: 0.7,
        maxTokens: maxTokensPerStage,
      )) {
        stage.write(token);
        yield token;
      }

      final generated = stage.toString();
      // Una etapa claramente más corta suele indicar que el modelo terminó
      // normalmente. Evitamos continuar respuestas vacías o repetitivas.
      final trimmed = generated.trimRight();
      final endedCleanly = RegExp(r'[.!?…]["”’)]?$').hasMatch(trimmed);
      final reachedStageBudget = generated.length >= maxTokensPerStage * 3;
      if (!reachedStageBudget || endedCleanly || generated.trim().isEmpty) break;

      if (previousStage == generated) break;
      previousStage = generated;
      final tailLimit = (_contextSize ~/ 2).clamp(256, 1200).toInt();
      final tail = generated.length > tailLimit
          ? generated.substring(generated.length - tailLimit)
          : generated;
      final continuationHistory = _fitPrompt([
        {
          'role': 'system',
          'text': 'Continúa la respuesta en español exactamente desde el punto donde terminó. No repitas el contenido anterior, no reinicies la explicación y completa los puntos pendientes. Pregunta original: $originalQuestion',
        },
        {'role': 'assistant', 'text': tail},
        {
          'role': 'user',
          'text': 'Continúa desde la última frase, manteniendo la coherencia y sin repetir.',
        },
      ]);
      messages = continuationHistory.map((item) => ChatMessage(
        role: item['role']!,
        content: item['text']!,
      )).toList();

    }
  }

  Future<void> dispose() async {
    if (_loaded) await _controller.dispose();
    _loaded = false;
    _modelPath = null;
  }
}
