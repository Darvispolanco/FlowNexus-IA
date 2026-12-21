/// Recuperación local y privada de contexto desde el historial completo.
/// No modifica ni elimina mensajes almacenados.
class ContextMemory {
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
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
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
    final candidates = <int>[];
    final start = history.length > recentMessages
        ? history.length - recentMessages
        : 0;
    final selected = <int>{};
    for (var i = start; i < history.length; i++) {
      selected.add(i);
    }

    final scored = <({int index, double score, int length})>[];
    for (var i = 0; i < start; i++) {
      final message = history[i];
      if (message['role'] == 'system') continue;
      final terms = _terms(message['text'] ?? '');
      if (terms.isEmpty || queryTerms.isEmpty) continue;
      final overlap = terms.intersection(queryTerms).length;
      if (overlap == 0) continue;
      final coverage = overlap / queryTerms.length;
      final density = overlap / terms.length;
      final recency = i / history.length;
      scored.add((
        index: i,
        score: coverage * 3 + density + recency * 0.15,
        length: (message['text'] ?? '').length,
      ));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    var used = selected.fold<int>(
      0,
      (sum, i) => sum + (history[i]['text'] ?? '').length,
    );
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
