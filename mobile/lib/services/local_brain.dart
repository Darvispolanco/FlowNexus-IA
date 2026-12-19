import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'package:path_provider/path_provider.dart';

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
  Future<String?> loadSavedModel() async {
    final files = (await _modelDir()).listSync().whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.gguf')).toList();
    if (files.isEmpty) return null;
    await loadModel(files.first.path);
    return files.first.path;
  }
  Future<String> importModel() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['gguf']);
    if (picked == null || picked.files.single.path == null) throw StateError('No se seleccionó un modelo.');
    final source = File(picked.files.single.path!);
    final target = File('${(await _modelDir()).path}/${source.uri.pathSegments.last}');
    if (source.path != target.path) await source.copy(target.path);
    await loadModel(target.path);
    return target.path;
  }
  Future<void> loadModel(String path) async {
    if (!Platform.isAndroid) throw UnsupportedError('Motor local disponible en Android.');
    final file=File(path);
    if (!await file.exists() || !path.toLowerCase().endsWith('.gguf')) throw ArgumentError('Modelo GGUF no válido.');
    if (_loaded) { await _controller.dispose(); _loaded=false; }
    final gpu=await _controller.detectGpu();
    final freeMb=gpu.freeRamBytes ~/ (1024*1024);
    final context=freeMb < 1200 ? 1024 : (freeMb < 2200 ? 2048 : 3072);
    final layers=gpu.vulkanSupported && freeMb >= 2500 ? gpu.recommendedGpuLayers : 0;
    await _controller.loadModel(
      modelPath:file.path,
      threads:Platform.numberOfProcessors.clamp(2,4).toInt(),
      contextSize:context,
      gpuLayers:layers,
    );
    _modelPath=file.path;
    _loaded=true;
  }
  Stream<String> answer(List<Map<String,String>> history) {
    if (!_loaded) throw StateError('Carga primero un modelo GGUF local.');
    final messages=history.map((m)=>ChatMessage(role:m['role'] ?? 'user',content:m['text'] ?? '')).toList();
    return _controller.generateChat(messages:messages,template:null,temperature:0.7,maxTokens:512);
  }
  Future<void> dispose() async { if (_loaded) await _controller.dispose(); _loaded=false; }
}
