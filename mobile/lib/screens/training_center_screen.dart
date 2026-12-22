import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class TrainingExample {
  const TrainingExample({required this.id,required this.prompt,required this.answer,required this.category,required this.scope,required this.createdAt});
  final String id,prompt,answer,category,scope;
  final DateTime createdAt;
  Map<String,dynamic> toJson()=>{'id':id,'prompt':prompt,'answer':answer,'category':category,'scope':scope,'createdAt':createdAt.toUtc().toIso8601String()};
  factory TrainingExample.fromJson(Map<String,dynamic> j)=>TrainingExample(id:j['id'] as String,prompt:j['prompt'] as String,answer:j['answer'] as String,category:j['category'] as String,scope:j['scope'] as String,createdAt:DateTime.tryParse(j['createdAt'] as String? ?? '')??DateTime.fromMillisecondsSinceEpoch(0));
}
class TrainingExampleStore {
  Future<File> _file() async { final root=await getApplicationSupportDirectory(); final dir=Directory('${root.path}/training_center'); if(!await dir.exists())await dir.create(recursive:true); return File('${dir.path}/examples.json');}
  Future<List<TrainingExample>> list() async { final f=await _file(); if(!await f.exists())return []; final raw=jsonDecode(await f.readAsString()); if(raw is! List)throw const FormatException('Archivo de entrenamiento no válido.'); return raw.map((e)=>TrainingExample.fromJson(Map<String,dynamic>.from(e as Map))).toList()..sort((a,b)=>b.createdAt.compareTo(a.createdAt));}
  Future<void> save(TrainingExample item) async {final items=await list();final i=items.indexWhere((e)=>e.id==item.id);if(i<0){items.add(item);}else{items[i]=item;}await _write(items);}
  Future<void> delete(String id) async {final items=await list();items.removeWhere((e)=>e.id==id);await _write(items);}
  Future<void> _write(List<TrainingExample> items) async {
    final f=await _file();
    final tmp=File('${f.path}.tmp');
    final backup=File('${f.path}.previous');
    try {
      await tmp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(items.map((e)=>e.toJson()).toList()),
        flush:true,
      );
      final check=jsonDecode(await tmp.readAsString());
      if(check is! List||check.length!=items.length) {
        throw const FormatException('No se pudo verificar el guardado.');
      }
      if(await backup.exists()) await backup.delete();
      final hadPrevious=await f.exists();
      if(hadPrevious) await f.rename(backup.path);
      try {
        await tmp.rename(f.path);
        if(await backup.exists()) await backup.delete();
      } catch (_) {
        if(await f.exists()) await f.delete();
        if(hadPrevious&&await backup.exists()) await backup.rename(f.path);
        rethrow;
      }
    } catch (_) {
      if(await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }
  Future<String> exportCandidates() async {final items=(await list()).where((e)=>e.scope=='candidate');return items.map((e)=>jsonEncode({'messages':[{'role':'user','content':e.prompt},{'role':'assistant','content':e.answer}],'category':e.category,'source':'user-authored','privacy':'approved-for-corpus-export'})).join('\n');}
}
class TrainingCenterScreen extends StatefulWidget {const TrainingCenterScreen({super.key});@override State<TrainingCenterScreen> createState()=>_TrainingCenterScreenState();}
class _TrainingCenterScreenState extends State<TrainingCenterScreen>{
 final _store=TrainingExampleStore();List<TrainingExample> _items=[];bool _loading=true;String? _error;
 @override void initState(){super.initState();_refresh();}
 Future<void> _refresh()async{try{final v=await _store.list();if(mounted)setState(()=>_items=v);}catch(e){if(mounted)setState(()=>_error=e.toString());}if(mounted)setState(()=>_loading=false);}
 Future<void> _edit([TrainingExample? old])async{
  final p=TextEditingController(text:old?.prompt??''),a=TextEditingController(text:old?.answer??'');String cat=old?.category??'Instrucciones',scope=old?.scope??'private';
  const cats=['Instrucciones','Razonamiento','Matemáticas','Investigación','Programación','Corrección','Privacidad','Conversación','Otro'];
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,sd)=>AlertDialog(title:Text(old==null?'Enseñar a FlowNexus':'Editar ejemplo'),content:SizedBox(width:520,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
   const Text('Pregunta o prompt'),TextField(controller:p,minLines:2,maxLines:5,decoration:const InputDecoration(hintText:'¿Qué debe aprender a responder?')),const SizedBox(height:12),
   const Text('Respuesta esperada'),TextField(controller:a,minLines:3,maxLines:8,decoration:const InputDecoration(hintText:'Escribe la respuesta correcta')),const SizedBox(height:12),
   const Text('Categoría'),DropdownButtonFormField<String>(value:cat,items:cats.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v){if(v!=null)sd(()=>cat=v);}),
   const SizedBox(height:8),const Text('Alcance y privacidad'),
   RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'private',groupValue:scope,title:const Text('Solo mi dispositivo'),subtitle:const Text('Privado; no se exporta al corpus.'),onChanged:(v)=>sd(()=>scope=v!)),
   RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'candidate',groupValue:scope,title:const Text('Candidato para el corpus'),subtitle:const Text('Solo se exporta manualmente y requiere revisión.'),onChanged:(v)=>sd(()=>scope=v!)),
  ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Guardar'))])));
  if(ok==true&&p.text.trim().isNotEmpty&&a.text.trim().isNotEmpty){await _store.save(TrainingExample(id:old?.id??DateTime.now().microsecondsSinceEpoch.toString(),prompt:p.text.trim(),answer:a.text.trim(),category:cat,scope:scope,createdAt:old?.createdAt??DateTime.now()));await _refresh();}
  else if(ok==true&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Completa el prompt y la respuesta.')));}
  p.dispose();a.dispose();
 }
 Future<void> _export()async{final data=await _store.exportCandidates();if(data.isEmpty){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No hay candidatos seleccionados para exportar.')));return;}final path=await FilePicker.platform.saveFile(dialogTitle:'Exportar candidatos',fileName:'flownexus-corpus-candidates.jsonl',bytes:Uint8List.fromList(utf8.encode('$data\n')));if(path!=null&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Exportado. Los ejemplos aún requieren revisión y validación.')));}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Centro de entrenamiento'),actions:[IconButton(tooltip:'Exportar candidatos JSONL',onPressed:_export,icon:const Icon(Icons.file_upload_outlined))]),floatingActionButton:FloatingActionButton.extended(onPressed:()=>_edit(),icon:const Icon(Icons.add),label:const Text('Enseñar')),body:_loading?const Center(child:CircularProgressIndicator()):Column(children:[
  const Padding(padding:EdgeInsets.all(16),child:Card(child:Padding(padding:EdgeInsets.all(14),child:Text('Añade un prompt y su respuesta correcta para construir tu biblioteca de ejemplos. Esto guarda memoria local; NO modifica los pesos del modelo. El entrenamiento neuronal real se realizará después con un corpus revisado y una GPU.',style:TextStyle(height:1.45))))),
  if(_error!=null)Text(_error!,style:const TextStyle(color:Colors.redAccent)),
  Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[Text('${_items.length} ejemplos'),const Spacer(),Text('${_items.where((e)=>e.scope=="candidate").length} candidatos')])),
  Expanded(child:_items.isEmpty?const Center(child:Text('Todavía no has enseñado ningún ejemplo.')):ListView.builder(padding:const EdgeInsets.fromLTRB(12,8,12,90),itemCount:_items.length,itemBuilder:(ctx,i){final e=_items[i];return Card(child:ListTile(isThreeLine:true,title:Text(e.prompt,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${e.category} · ${e.scope=="private"?"Privado":"Candidato al corpus"}\n${e.answer}',maxLines:3,overflow:TextOverflow.ellipsis),leading:Icon(e.scope=="private"?Icons.lock_outline:Icons.fact_check_outlined),onTap:()=>_edit(e),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()async{await _store.delete(e.id);await _refresh();})));})),
 ]));
}
