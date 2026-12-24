import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../controllers/workspace_controller.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_store.dart';
import '../models/workspace_models.dart';
import 'workspace_setup_screen.dart';
import 'workspace_subject_screen.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key,required this.uid,required this.initial,
    required this.repo,required this.onOpen});
  final String uid;
  final UserProfileData initial;
  final NotesRepository repo;
  final ValueChanged<PdfNote> onOpen;
  @override
  State<WorkspaceScreen> createState()=>_WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final controller=WorkspaceController(WorkspaceRepository(widget.repo),WorkspaceStore(widget.uid));
  bool loading=true;
  @override
  void initState(){super.initState();unawaited(_initialize());}
  Future<void> _initialize() async {
    final p=await controller.initial(widget.initial);
    if(!mounted)return;
    if(p!=null){unawaited(controller.start(p));}
    else {setState(()=>loading=false);}
  }
  Future<void> _setup() async {
    final p=await Navigator.of(context).push<WorkspaceProfile>(MaterialPageRoute(builder:(_)=>
      WorkspaceSetupScreen(initial:widget.initial,onCreate:(u,c)async{
        try{return await controller.repository.resolve(u,course:c);}catch(_){return null;}
      })));
    if(!mounted||p==null)return;
    setState(()=>loading=true);
    unawaited(controller.start(p));
  }
  @override
  void dispose(){controller.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Workspace'),
    actions:[IconButton(tooltip:'Refresh collection',onPressed:()=>unawaited(controller.refresh()),
      icon:const Icon(Icons.refresh))]),
    body:SafeArea(child:ValueListenableBuilder<WorkspaceProfile?>(valueListenable:controller.profile,
      builder:(ctx,p,_){
        if(p==null)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(
          mainAxisSize:MainAxisSize.min,children:[
            Icon(Icons.school_outlined,size:48,color:Theme.of(ctx).colorScheme.primary),
            const SizedBox(height:16),
            Text(loading?'Building your workspace':'Your study space',style:Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height:12),
            ValueListenableBuilder<String>(valueListenable:controller.status,builder:(_,status,__)=>Text(
              loading?status:'Collect your course notes, syllabus and PYQs in one place.',textAlign:TextAlign.center)),
            const SizedBox(height:16),
            if(loading) const LinearProgressIndicator(),
            if(!loading) FilledButton(onPressed:_setup,child:const Text('Set up workspace')),
            if(loading) TextButton(onPressed:()=>setState(()=>loading=false),child:const Text('Set up manually')),
          ])));
        return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Padding(padding:const EdgeInsets.fromLTRB(20,12,20,8),child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[Text(p.branch,style:Theme.of(ctx).textTheme.headlineSmall),
              Text('${p.university} · ${p.semester}',style:Theme.of(ctx).textTheme.bodySmall),
              if(p.course.isNotEmpty)Text(p.course)])),
          _CollectionStatus(controller:controller),
          const Padding(padding:EdgeInsets.fromLTRB(20,16,20,4),child:Text('Subjects',style:TextStyle(fontWeight:FontWeight.w600))),
          Expanded(child:ListView.separated(itemCount:p.subjects.length,
            separatorBuilder:(_,__)=>const Divider(height:1,indent:64),
            itemBuilder:(_,i){final s=controller.subjects[p.subjects[i].id]!;
              return _SubjectRow(key:ValueKey(s.subject.id),state:s,onTap:()=>Navigator.of(ctx).push<void>(
                MaterialPageRoute(builder:(_)=>WorkspaceSubjectScreen(state:s,controller:controller,onOpen:widget.onOpen))));})),
        ]);
      })));
}

class _CollectionStatus extends StatelessWidget {
  const _CollectionStatus({required this.controller});
  final WorkspaceController controller;
  @override
  Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:8),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      ValueListenableBuilder<String>(valueListenable:controller.status,builder:(_,text,__)=>Text(text,
        style:Theme.of(context).textTheme.bodySmall)),
      const SizedBox(height:8),
      ValueListenableBuilder<double>(valueListenable:controller.progress,builder:(_,v,__) =>
        v>=1?const SizedBox.shrink():LinearProgressIndicator(value:v==0?null:v)),
    ]));
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({super.key,required this.state,required this.onTap});
  final WorkspaceSubjectState state;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context)=>ListTile(leading:const Icon(Icons.menu_book_outlined),
    title:Text(state.subject.name),trailing:const Icon(Icons.chevron_right),onTap:onTap,
    subtitle:ValueListenableBuilder<List<WorkspaceResource>>(valueListenable:state.resources,builder:(_,rows,__) {
      int count(WorkspaceCategory c)=>rows.where((r)=>r.category==c).length;
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('${count(WorkspaceCategory.notes)} notes · ${count(WorkspaceCategory.pyqs)} PYQs · ${count(WorkspaceCategory.books)} books'),
        ValueListenableBuilder<List<SyllabusUnit>>(valueListenable:state.units,builder:(_,units,__) =>
          units.isEmpty?const SizedBox.shrink():Padding(padding:const EdgeInsets.only(top:6),
            child:LinearProgressIndicator(value:units.where((u)=>u.completed).length/units.length))),
      ]);
    }));
}
