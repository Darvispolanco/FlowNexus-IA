/// Metadatos bibliográficos verificados por el usuario o un proveedor de búsqueda.
enum SourceKind { webpage, journalArticle, book }

class ResearchSource {
  const ResearchSource({
    required this.title,
    required this.url,
    this.authors = const [],
    this.year,
    this.publisher,
    this.doi,
    this.kind = SourceKind.webpage,
    this.journal,
    this.volume,
    this.issue,
    this.pages,
  });

  final String title;
  final String url;
  final List<String> authors;
  final int? year;
  final String? publisher;
  final String? doi;
  final SourceKind kind;
  final String? journal;
  final String? volume;
  final String? issue;
  final String? pages;

  /// Campos que requieren verificación; nunca se rellenan con datos inventados.
  List<String> get missingFields => [
    if (title.trim().isEmpty) 'título',
    if (authors.where((a) => a.trim().isNotEmpty).isEmpty) 'autor',
    if (year == null) 'año',
    if (kind == SourceKind.journalArticle) ...[
      if (journal?.trim().isEmpty ?? true) 'revista',
      if (volume?.trim().isEmpty ?? true) 'volumen',
      if (issue?.trim().isEmpty ?? true) 'número',
      if (pages?.trim().isEmpty ?? true) 'páginas',
    ],
    if ((doi?.trim().isEmpty ?? true) && url.trim().isEmpty) 'DOI o URL',
  ];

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
    if (kind == SourceKind.journalArticle) {
      final name = journal?.trim() ?? '';
      final vol = volume?.trim() ?? '';
      final num = issue?.trim() ?? '';
      final range = pages?.trim() ?? '';
      var publication = name;
      if (vol.isNotEmpty) publication += '${publication.isEmpty ? '' : ', '}$vol';
      if (num.isNotEmpty) publication += '($num)';
      if (range.isNotEmpty) publication += '${publication.isEmpty ? '' : ', '}$range';
      if (publication.isNotEmpty) parts.add(publication);
    }
    final site = kind == SourceKind.journalArticle ? null : publisher?.trim();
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
    'publisher': publisher, 'doi': doi, 'kind': kind.name,
    'journal': journal, 'volume': volume, 'issue': issue, 'pages': pages,
  };

  factory ResearchSource.fromJson(Map<String, dynamic> json) => ResearchSource(
    title: json['title'] as String? ?? '',
    url: json['url'] as String? ?? '',
    authors: (json['authors'] as List<dynamic>? ?? const []).whereType<String>().toList(),
    year: json['year'] as int?,
    publisher: json['publisher'] as String?,
    doi: json['doi'] as String?,
    kind: SourceKind.values.firstWhere((k) => k.name == json['kind'], orElse: () => SourceKind.webpage),
    journal: json['journal'] as String?, volume: json['volume'] as String?,
    issue: json['issue'] as String?, pages: json['pages'] as String?,
  );
}
