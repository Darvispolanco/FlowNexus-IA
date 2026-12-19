/// Metadatos bibliográficos verificados por el usuario o un proveedor de búsqueda.
class ResearchSource {
  const ResearchSource({
    required this.title,
    required this.url,
    this.authors = const [],
    this.year,
    this.publisher,
    this.doi,
  });

  final String title;
  final String url;
  final List<String> authors;
  final int? year;
  final String? publisher;
  final String? doi;

  /// Referencia básica para una página web; no inventa datos ausentes.
  /// Los autores deben venir ya formateados (Apellido, Inicial.).
  String apa7() {
    final parts = <String>[];
    final names = authors.where((a) => a.trim().isNotEmpty).map((a) => a.trim()).toList();
    if (names.isNotEmpty) {
      parts.add(names.length == 1 ? names.first : '${names.sublist(0, names.length - 1).join(', ')}, & ${names.last}');
    }
    if (names.isEmpty) parts.add(title.trim());
    parts.add(year == null ? '(s. f.)' : '($year)');
    if (names.isNotEmpty) parts.add(title.trim());
    final site = publisher?.trim();
    if (site != null && site.isNotEmpty && !names.contains(site)) parts.add(site);
    final identifier = doi?.trim();
    final link = identifier != null && identifier.isNotEmpty
        ? (identifier.startsWith('https://doi.org/') ? identifier : 'https://doi.org/$identifier')
        : url.trim();
    final prefix = parts.map((p) => p.endsWith('.') || p.endsWith(')') ? p : '$p.').join(' ');
    return link.isEmpty ? prefix : '$prefix $link';
  }

  Map<String, dynamic> toJson() => {
    'title': title, 'url': url, 'authors': authors, 'year': year,
    'publisher': publisher, 'doi': doi,
  };

  factory ResearchSource.fromJson(Map<String, dynamic> json) => ResearchSource(
    title: json['title'] as String? ?? '',
    url: json['url'] as String? ?? '',
    authors: (json['authors'] as List<dynamic>? ?? const []).whereType<String>().toList(),
    year: json['year'] as int?,
    publisher: json['publisher'] as String?,
    doi: json['doi'] as String?,
  );
}
