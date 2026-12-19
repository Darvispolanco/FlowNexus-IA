import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'crossref_research.dart';
import 'research_source.dart';

/// La búsqueda solo envía el término escrito a Crossref.
class ResearchDialog extends StatefulWidget {
  const ResearchDialog({super.key});
  @override
  State<ResearchDialog> createState() => _ResearchDialogState();
}

class _ResearchDialogState extends State<ResearchDialog> {
  final _query = TextEditingController();
  List<ResearchSource> _results = [];
  bool _busy = false;
  String? _status;
  @override
  void dispose() { _query.dispose(); super.dispose(); }

  Future<void> _search() async {
    if (_busy || _query.text.trim().isEmpty) return;
    setState(() { _busy = true; _status = null; _results = []; });
    try {
      final results = await const CrossrefResearch().search(_query.text);
      if (!mounted) return;
      setState(() { _results = results; _status = results.isEmpty ? 'No se encontraron resultados.' : null; });
    } catch (e) {
      if (mounted) setState(() => _status = 'No se pudo consultar Crossref. Comprueba la conexión e inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Buscar fuentes académicas'),
    content: SizedBox(width: 500, height: MediaQuery.sizeOf(context).height * 0.52, child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Solo se envía la consulta escrita a Crossref, no la conversación.', maxLines: 3, overflow: TextOverflow.ellipsis),
        TextField(controller: _query, decoration: const InputDecoration(labelText: 'Tema, título o DOI'), onSubmitted: (_) => _search()),
        const SizedBox(height: 8),
        FilledButton(onPressed: _busy ? null : _search, child: const Text('Buscar')),
        if (_busy) const LinearProgressIndicator(),
        if (_status != null) Text(_status!),
        Expanded(child: ListView.builder(itemCount: _results.length, itemBuilder: (context, i) {
          final source = _results[i];
          return ListTile(
            title: Text(source.title),
            subtitle: Text(source.missingFields.isEmpty ? source.apa7() : 'Faltan: ${source.missingFields.join(', ')}\n${source.apa7()}'),
            onTap: () => Navigator.pop(context, source),
            trailing: IconButton(tooltip: 'Copiar referencia APA', icon: const Icon(Icons.copy), onPressed: () async {
              await Clipboard.setData(ClipboardData(text: source.apa7()));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Referencia copiada.')));
            }),
          );
        })),
      ],
    )),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
  );
}
