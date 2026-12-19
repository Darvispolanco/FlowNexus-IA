import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FlowNexusApp());
}

class FlowNexusApp extends StatelessWidget {
  const FlowNexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF101827);
    const panel = Color(0xFF192438);
    const accent = Color(0xFF8B7CFF);
    return MaterialApp(
      title: 'FlowNexus AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navy,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: panel,
        ),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panel,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: const ChatScreen(),
    );
  }
}

class ChatMessage {
  const ChatMessage(this.role, this.text);
  final String role;
  final String text;

  Map<String, String> toJson() => {'role': role, 'text': text};
  factory ChatMessage.fromJson(Map<String, dynamic> json) =>
      ChatMessage(json['role'] as String, json['text'] as String);
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _storage = FlutterSecureStorage();
  static const _apiUrl = 'https://api.openai.com/v1/responses';
  static const _accent = Color(0xFF9B8CFF);

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _busy = false;
  String _model = 'gpt-5.6';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('chat_history');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _messages.addAll(decoded.map((e) =>
            ChatMessage.fromJson(Map<String, dynamic>.from(e))));
      });
    } catch (_) {
      await prefs.remove('chat_history');
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'chat_history',
      jsonEncode(_messages.map((m) => m.toJson()).toList()),
    );
  }

  Future<void> _settings() async {
    final keyController = TextEditingController(
      text: await _storage.read(key: 'openai_api_key') ?? '',
    );
    final modelController = TextEditingController(text: _model);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Configuración de FlowNexus'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'La clave se guarda cifrada en el almacenamiento seguro del dispositivo. '
                'No la compartas ni la publiques.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: keyController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'OpenAI API key',
                  hintText: 'sk-…',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: modelController,
                decoration: const InputDecoration(labelText: 'Modelo API'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final key = keyController.text.trim();
              if (key.isEmpty) {
                await _storage.delete(key: 'openai_api_key');
              } else {
                await _storage.write(key: 'openai_api_key', value: key);
              }
              setState(() => _model = modelController.text.trim().isEmpty
                  ? 'gpt-5.6'
                  : modelController.text.trim());
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    keyController.dispose();
    modelController.dispose();
  }

  Future<String> _requestAnswer() async {
    final key = await _storage.read(key: 'openai_api_key');
    if (key == null || key.isEmpty) {
      throw Exception('Configura tu OpenAI API key desde el icono de ajustes.');
    }
    final history = _messages
        .take(_messages.length - 1)
        .toList()
        .reversed
        .take(20)
        .toList()
        .reversed
        .map((m) => {'role': m.role, 'content': m.text})
        .toList();

    final response = await http
        .post(
          Uri.parse(_apiUrl),
          headers: {
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': _model,
            'instructions':
                'Eres FlowNexus AI, un asistente de investigación y programación. '
                'Responde en español cuando el usuario escriba en español. '
                'Sé preciso, no inventes datos y reconoce tus limitaciones.',
            'input': history,
          }),
        )
        .timeout(const Duration(seconds: 90));

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = data['error'];
      throw Exception(error is Map ? error['message'] : 'Error HTTP ${response.statusCode}');
    }
    final direct = data['output_text'];
    if (direct is String && direct.isNotEmpty) return direct;

    final output = data['output'] as List<dynamic>? ?? [];
    final texts = <String>[];
    for (final item in output) {
      if (item is Map && item['content'] is List) {
        for (final part in item['content'] as List) {
          if (part is Map && part['type'] == 'output_text' && part['text'] is String) {
            texts.add(part['text'] as String);
          }
        }
      }
    }
    if (texts.isEmpty) throw Exception('El modelo no devolvió texto.');
    return texts.join('\n');
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    setState(() {
      _messages.add(ChatMessage('user', text));
      _busy = true;
    });
    await _saveHistory();
    try {
      final answer = await _requestAnswer();
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage('assistant', answer)));
      await _saveHistory();
    } catch (error) {
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage(
        'assistant',
        'No se pudo completar la solicitud. $error',
      )));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
  }

  Future<void> _clearChat() async {
    setState(() => _messages.clear());
    await _saveHistory();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('FlowNexus AI', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('Tu centro de inteligencia', style: TextStyle(fontSize: 11, color: Colors.white60)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Nueva conversación',
            onPressed: _clearChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: 'Configuración',
            onPressed: _settings,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? _welcome()
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    itemCount: _messages.length + (_busy ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_busy && index == _messages.length) {
                        return const _TypingBubble();
                      }
                      final message = _messages[index];
                      final isUser = message.role == 'user';
                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .86,
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isUser ? const Color(0xFF5145A5) : const Color(0xFF1B2940),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: SelectableText(message.text),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        hintText: 'Escribe a FlowNexus…',
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 52,
                    width: 52,
                    child: FilledButton(
                      onPressed: _busy ? null : _send,
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                      ),
                      child: _busy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.arrow_upward_rounded),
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

  Widget _welcome() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF7768E8), Color(0xFF35B7C9)]),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.hub_rounded, size: 42, color: Colors.white),
              ),
              const SizedBox(height: 22),
              const Text('Piensa. Investiga. Construye.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const Text(
                'FlowNexus reúne tu asistente de IA y tus proyectos en un solo lugar.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, height: 1.5),
              ),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                onPressed: _settings,
                icon: const Icon(Icons.key_rounded),
                label: const Text('Configurar conexión de IA'),
              ),
            ],
          ),
        ),
      );
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF1B2940),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('FlowNexus está pensando…', style: TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      );
}
