import 'package:flutter_test/flutter_test.dart';
import 'package:flownexus/services/context_memory.dart';

void main() {
  group('ContextMemory', () {
    test('recupera un mensaje antiguo relacionado con la consulta', () {
      final history = <Map<String, String>>[
        {'role': 'user', 'text': 'Flutter Android tuvo un error JNI al cargar el modelo GGUF.'},
        {'role': 'assistant', 'text': 'Se debe revisar la compatibilidad del plugin nativo.'},
        {'role': 'user', 'text': 'Hablemos de recetas de cocina y pan.'},
        {'role': 'assistant', 'text': 'Una receta puede incluir harina y agua.'},
        {'role': 'user', 'text': 'Volvamos al problema de Flutter Android y el modelo GGUF.'},
      ];
      final result = ContextMemory().selectRelevant(
        history: history,
        query: 'Flutter Android error al cargar modelo GGUF',
        maxCharacters: 1200,
      );
      expect(result.last, history.last);
      expect(result.any((m) => (m['text'] ?? '').contains('error JNI')), isTrue);
      expect(result.any((m) => (m['text'] ?? '').contains('receta')), isFalse);
    });

    test('mantiene el orden cronológico y no modifica el historial original', () {
      final history = <Map<String, String>>[
        {'role': 'user', 'text': 'Proyecto FlowNexus memoria contextual.'},
        {'role': 'assistant', 'text': 'Se diseñó recuperación semántica local.'},
        {'role': 'user', 'text': 'Consulta actual sobre memoria contextual.'},
      ];
      final original = history.map((m) => Map<String, String>.from(m)).toList();
      final result = ContextMemory().selectRelevant(
        history: history,
        query: 'memoria contextual FlowNexus',
        maxCharacters: 1000,
      );
      expect(result.last, history.last);
      final positions = result.map((m) => history.indexWhere((original) => original['text'] == m['text'])).toList();
      expect(positions, orderedEquals([...positions]..sort()));
      expect(history, original);
    });

    test('extrae una oración relevante de una respuesta histórica extensa', () {
      final longAnswer = '${List.filled(30, 'Contenido general sin relación. ').join()}Flutter presentó un error JNI al cargar el modelo GGUF. ${List.filled(20, 'Más contenido irrelevante. ').join()}';
      final history = <Map<String, String>>[
        {'role': 'assistant', 'text': longAnswer},
        {'role': 'user', 'text': '¿Qué recuerdas del error JNI de Flutter?'},
      ];
      final result = ContextMemory().selectRelevant(
        history: history,
        query: 'error JNI Flutter modelo GGUF',
        maxCharacters: 100,
      );
      expect(result.first['text'], contains('error JNI'));
      expect(history.first['text'], longAnswer);
      expect(result.first['text']!.length, lessThanOrEqualTo(100));
    });

    test('no comparte contexto que no esté en el historial entregado', () {
      final history = <Map<String, String>>[
        {'role': 'user', 'text': 'Este proyecto usa Flutter.'},
        {'role': 'user', 'text': '¿Qué recuerdas de Flutter?'},
      ];
      final result = ContextMemory().selectRelevant(
        history: history,
        query: 'Flutter',
        maxCharacters: 500,
      );
      expect(result.every((m) => !(m['text'] ?? '').contains('otro usuario')), isTrue);
    });
  });
}
