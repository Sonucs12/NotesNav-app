import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/note_models.dart';
import '../../../services/web_resource_search.dart';
import '../controllers/workspace_controller.dart';
import '../models/workspace_models.dart';

class WorkspaceSubjectScreen extends StatelessWidget {
  const WorkspaceSubjectScreen({super.key, required this.state, required this.controller, required this.onOpen});
  final WorkspaceSubjectState state;
  final WorkspaceController controller;
  final ValueChanged<PdfNote> onOpen;
  Future<void> _open(BuildContext context, WorkspaceResource row) async {
    if (row.note != null) { onOpen(row.note!); return; }
    final web = row.web!;
    if (web.isPdf) { onOpen(web.asNote()); return; }
    try {
      if (WebResource.validUrl(web.url) && await launchUrl(Uri.parse(web.url), mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to open resource')));
  }
  Future<void> _save(BuildContext context,List<SyllabusUnit> next) async {
    try { await controller.saveUnits(state,next); }
    catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to save syllabus'))); }
  }
  Future<void> _add(BuildContext context) async {
    String title = '';
    final result = await showDialog<String>(context: context,builder:(ctx) => AlertDialog(
      title: const Text('Add syllabus unit'),
      content: TextField(autofocus: true, maxLength: 150, onChanged:(v)=>title=v,
        decoration: const InputDecoration(hintText:'Unit or chapter name')),
      actions: [TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,title.trim()),child:const Text('Add'))]));
    if (!context.mounted || result == null || result.isEmpty) return;
    final units = state.units.value;
    if (units.any((u)=>workspaceName(u.title)==workspaceName(result))) return;
    await _save(context,[...units,SyllabusUnit(result)]);
  }
  @override
  Widget build(BuildContext context) => DefaultTabController(length: 4, child: Scaffold(
    appBar: AppBar(title: Text(state.subject.name), bottom: const TabBar(isScrollable:true,
      tabs:[Tab(text:'Syllabus'),Tab(text:'Notes'),Tab(text:'PYQs'),Tab(text:'Books')])),
    body: Column(children:[
      ValueListenableBuilder<bool>(valueListenable: state.busy, builder:(_,busy,__) =>
        busy ? const LinearProgressIndicator() : const SizedBox.shrink()),
      Expanded(child: TabBarView(children:[
        Column(children:[
          Expanded(child: CustomScrollView(slivers:[
            SliverToBoxAdapter(child: ValueListenableBuilder<List<SyllabusUnit>>(valueListenable:state.units,builder:(ctx,units,_) {
              final completed=units.where((u)=>u.completed).length;
              return Column(children:[
                ListTile(title:Text(units.isEmpty?'Track your syllabus':'$completed of ${units.length} units completed'),
                  subtitle:const Text('Mark units complete after studying'),
                  trailing:IconButton(tooltip:'Add unit',onPressed:()=>_add(ctx),icon:const Icon(Icons.add))),
                if(units.isNotEmpty) LinearProgressIndicator(value:completed/units.length),
              ]);
            })),
            ValueListenableBuilder<List<SyllabusUnit>>(valueListenable:state.units,builder:(ctx,units,_) =>
              SliverList.builder(itemCount:units.length,itemBuilder:(_,i)=>CheckboxListTile(
                key:ValueKey(units[i].title),title:Text(units[i].title),value:units[i].completed,
                onChanged:(v){final next=[...units];next[i]=SyllabusUnit(units[i].title,completed:v==true);_save(ctx,next);}))),
            const SliverToBoxAdapter(child:ListTile(title:Text('Syllabus documents'),subtitle:Text('Verify the course before marking units.'))),
            ValueListenableBuilder<List<WorkspaceResource>>(valueListenable:state.resources,builder:(ctx,all,_) {
              final rows=all.where((r)=>r.category==WorkspaceCategory.syllabus).toList();
              return SliverList.builder(itemCount:rows.length,itemBuilder:(_,i)=>_ResourceRow(row:rows[i],onTap:()=>_open(ctx,rows[i])));
            }),
          ])),
        ]),
        for(final category in const [WorkspaceCategory.notes,WorkspaceCategory.pyqs,WorkspaceCategory.books])
          ValueListenableBuilder<List<WorkspaceResource>>(valueListenable:state.resources,builder:(ctx,all,_) {
            final rows=all.where((r)=>r.category==category).toList(growable:false);
            if(rows.isEmpty) return const Center(child:Text('No matching resources yet.'));
            return ListView.separated(key:PageStorageKey(category),itemCount:rows.length,
              separatorBuilder:(_,__)=>const Divider(height:1,indent:64),
              itemBuilder:(_,i)=>_ResourceRow(row:rows[i],onTap:()=>_open(ctx,rows[i])));
          }),
      ])),
    ])));
}

class _ResourceRow extends StatelessWidget {
  const _ResourceRow({required this.row,required this.onTap});
  final WorkspaceResource row;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context)=>ListTile(key:ValueKey(row.key),leading:Icon(
    row.note?.isPremium==true?Icons.lock_outline:Icons.description_outlined),
    title:Text(row.title,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(row.source),
    trailing:const Icon(Icons.chevron_right),onTap:onTap);
}
