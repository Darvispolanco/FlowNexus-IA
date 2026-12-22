/// Recuperación local y privada de contexto desde el historial completo.
/// No modifica ni elimina mensajes almacenados.
class ContextMemory {
  static const _followUpTerms = <String>{
    'si', 'sí', 'hazlo', 'continua', 'continúe', 'continúa', 'sigue',
    'adelante', 'correcto', 'eso', 'ok', 'vale', 'perfecto', 'procede',
  };
  static const _stopWords = <String>{
    'para','como','pero','porque','cuando','donde','desde','hasta','sobre',
    'entre','este','esta','estos','estas','tambien','tiene','tienen','puede',
    'pueden','hacer','hace','hacia','con','sin','una','uno','unos','unas',
    'los','las','del','por','que','qué','de','la','el','en','y','o','a',
    'es','son','ser','se','su','sus','al','lo','le','les','ya','muy',
    'the','and','for','with','from','that','this','are','was','were',
  };

  Set<String> _terms(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ]+'), ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.length > 2 && !_stopWords.contains(word))
      .toSet();

  String _excerpt(String text, Set<String> queryTerms, int budget) {
    if (text.length <= budget) return text;
    if (budget <= 0) return '';
    if (queryTerms.isEmpty) return text.substring(text.length - budget);

    final pieces = <({int start, int end, int score})>[];
    var start = 0;
    for (final match in RegExp(r'[.!?]\s+').allMatches(text)) {
      final end = match.end;
      final sentence = text.substring(start, end).trim();
      final overlap = _terms(sentence).intersection(queryTerms).length;
      if (sentence.isNotEmpty && overlap > 0) {
        pieces.add((start: start, end: end, score: overlap));
      }
      start = end;
    }
    if (start < text.length) {
      final sentence = text.substring(start).trim();
      final overlap = _terms(sentence).intersection(queryTerms).length;
      if (sentence.isNotEmpty && overlap > 0) {
        pieces.add((start: start, end: text.length, score: overlap));
      }
    }
    pieces.sort((a, b) => b.score.compareTo(a.score));
    final chosen = <({int start, int end, int score})>[];
    var used = 0;
    for (final piece in pieces) {
      final value = text.substring(piece.start, piece.end).trim();
      if (value.length > budget - used) continue;
      chosen.add(piece);
      used += value.length;
    }
    if (chosen.isEmpty) {
      final first = pieces.isEmpty ? text : text.substring(pieces.first.start, pieces.first.end).trim();
      return first.length <= budget ? first : first.substring(0, budget);
    }
    chosen.sort((a, b) => a.start.compareTo(b.start));
    return chosen
        .map((piece) => text.substring(piece.start, piece.end).trim())
        .join(' ');
  }

  /// Recupera mensajes recientes para seguimientos y fragmentos relevantes
  /// de mensajes antiguos para consultas específicas. Nunca altera el archivo.
  List<Map<String, String>> selectRelevant({
    required List<Map<String, String>> history,
    required String query,
    required int maxCharacters,
    int recentMessages = 8,
  }) {
    if (history.isEmpty) return const [];
    final queryTerms = _terms(query);
    final lastIndex = history.length - 1;
    final isFollowUp = queryTerms.isEmpty || queryTerms.every(_followUpTerms.contains);
    final scored = <({int index, double score, String text})>[];

    for (var i = 0; i < lastIndex; i++) {
      final message = history[i];
      if (message['role'] == 'system') continue;
      final text = message['text'] ?? '';
      if (text.trim().isEmpty) continue;
      final terms = _terms(text);
      final overlap = terms.intersection(queryTerms).length;
      final coverage = queryTerms.isEmpty ? 0.0 : overlap / queryTerms.length;
      final density = terms.isEmpty ? 0.0 : overlap / terms.length;
      final recency = (i + 1) / history.length;
      final recentBonus = isFollowUp && lastIndex - i <= recentMessages ? 0.12 : 0.0;
      final score = coverage * 3 + density + recency * 0.15 + recentBonus;
      if (overlap > 0 || (isFollowUp && recentBonus > 0)) {
        scored.add((index: i, score: score, text: text));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final selected = <int, Map<String, String>>{
      lastIndex: Map<String, String>.from(history[lastIndex]),
    };
    var used = 0;
    for (final item in scored) {
      final remaining = maxCharacters - used;
      if (remaining <= 0) break;
      final excerpt = _excerpt(item.text, queryTerms, remaining);
      if (excerpt.isEmpty) continue;
      selected[item.index] = {
        'role': history[item.index]['role'] ?? 'assistant',
        'text': excerpt,
      };
      used += excerpt.length;
    }
    final ordered = selected.keys.toList()..sort();
    return ordered.map((index) => selected[index]!).toList(growable: false);
  }
}
