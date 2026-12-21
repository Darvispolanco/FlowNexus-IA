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

  /// Conserva los turnos recientes y añade los antiguos con mayor relación.
  /// El orden cronológico se restaura antes de devolver el contexto.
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
    final selected = <int>{lastIndex};
    final scored = <({int index, double score, int length})>[];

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
      if (score > 0) {
        scored.add((index: i, score: score, length: text.length));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    var used = 0;
    for (final item in scored) {
      if (used + item.length > maxCharacters) continue;
      selected.add(item.index);
      used += item.length;
    }
    final ordered = selected.toList()..sort();
    return ordered
        .map((i) => Map<String, String>.from(history[i]))
        .toList(growable: false);
  }
}
