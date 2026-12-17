import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/utils/file_size.dart';
import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../ui/screens/pdf_reader_screen.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_search_field.dart';
import '../../ui/widgets/app_segmented_tabs.dart';
import '../../ui/widgets/app_select.dart';
import '../../ui/widgets/app_form_field.dart';
import '../../ui/widgets/list_row_style.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/note_tile.dart';
import '../../ui/widgets/section_card.dart';
import '../../ui/widgets/ui_spacing.dart';
import '../pdf_studio/services/studio_files.dart';
import 'library_store.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.service, required this.offline});
  final OfflinePdfService service;
  final Widget offline;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}
class _LibraryScreenState extends State<LibraryScreen> {
  final _pages = PageController();
  int _index = 0;
  @override
  void dispose() { _pages.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: UiSpacing.page, child: AppSegmentedTabs<int>(
      items: const [AppTabItem(value:0,label:'Offline'),AppTabItem(value:1,label:'Library Space')],
      selected:_index, onChanged:(i) => _pages.animateToPage(i,
        duration: MediaQuery.disableAnimationsOf(context) ? const Duration(milliseconds:1) : const Duration(milliseconds:260),
        curve: Curves.easeOutCubic))),
    Expanded(child: PageView(controller:_pages, onPageChanged:(i)=>setState(()=>_index=i),
      children:[_KeepPage(child:widget.offline), _KeepPage(child:LibrarySpace(service:widget.service))])),
  ]);
}
class _KeepPage extends StatefulWidget {
  const _KeepPage({required this.child});
  final Widget child;
  @override
  State<_KeepPage> createState()=>_KeepPageState();
}
class _KeepPageState extends State<_KeepPage> with AutomaticKeepAliveClientMixin {
  @override bool get wantKeepAlive=>true;
  @override Widget build(BuildContext context){super.build(context);return widget.child;}
}

class LibrarySpace extends StatefulWidget {
  const LibrarySpace({super.key, required this.service});
  final OfflinePdfService service;
  @override
  State<LibrarySpace> createState()=>_LibrarySpaceState();
}
class _LibrarySpaceState extends State<LibrarySpace> {
  late final _store = LibraryStore(widget.service.userId);
  final _scroll = ScrollController();
  List<LibraryEntry> _entries = [];
  Map<String, LibraryEntry> _byId = {};
  Map<String, List<LibraryEntry>> _children = {};
  final _selected = <String>{};
  String _parent = '', _query = '', _sort = 'Name';
  bool _loading = true, _busy = false, _failed = false;
  int _seq=0;
  bool get _active => mounted && widget.service.active.value;
  String _id()=>'${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
  @override
  void initState(){super.initState();_load();}
  @override
  void dispose(){_scroll.dispose();super.dispose();}
  void _index(){
    _byId = {for(final e in _entries)e.id:e};
    _children = {};
    for(final e in _entries){(_children[e.parent]??=[]).add(e);}
  }
  Future<void> _load() async {
    try {
      final entries = await _store.load();
      if(_active)setState((){_entries=entries;_index();_loading=false;_failed=false;});
    } catch(_){if(_active)setState((){_loading=false;_failed=true;});}
  }
  Future<void> _run(Future<void> Function() action) async {
    if(!_active||_busy||_loading||_failed)return;
    setState(()=>_busy=true);
    try {await action();}
    catch(e){if(_active)showError(context,e,fallback:'Could not complete the library action.');}
    finally{if(_active)setState(()=>_busy=false);}
  }
  Future<void> _save(List<LibraryEntry> next) async {
    if(!_active)return;
    await _store.save(next);
    if(_active)setState((){_entries=next;_index();_selected.clear();});
  }
  String _path(String id){
    final names=<String>[], seen=<String>{};
    while(id.isNotEmpty && seen.add(id)){
      final e=_byId[id];if(e==null)break;names.add(e.name);id=e.parent;
    }
    return names.isEmpty?'Library Space':names.reversed.join(' / ');
  }
  void _go(String id){
    if(_busy)return;
    setState((){_parent=id;_query='';_selected.clear();});
    if(_scroll.hasClients)_scroll.jumpTo(0);
  }
  Future<String?> _name(String title,String initial) async {
    var value=initial;
    return showAppBottomSheet<String>(context:context,builder:(ctx)=>Padding(
      padding:EdgeInsets.fromLTRB(16,0,16,16+MediaQuery.viewInsetsOf(ctx).bottom),
      child:SingleChildScrollView(primary:true,child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.stretch,spacing:12,children:[
        SheetHeading(title:title,icon:Icons.edit_outlined),
        AppFormField(initialValue:initial,decoration:const InputDecoration(labelText:'Name'),
          onChanged:(v)=>value=v,onFieldSubmitted:(_){if(value.trim().isNotEmpty)Navigator.pop(ctx,value.trim());}),
        FilledButton(onPressed:(){if(value.trim().isEmpty){showMessage(ctx,'Enter a name.');return;}
          Navigator.pop(ctx,value.trim());},child:const Text('Save')),
      ]))));
  }
  bool _duplicate(List<LibraryEntry> items,String parent,String name,{String? except}) =>
    items.any((e)=>e.parent==parent&&e.id!=except&&e.name.toLowerCase()==name.toLowerCase());
  Future<void> _newFolder()=>_run(()async{
    final name=await _name('New folder','');
    if(name==null||!_active)return;
    if(_duplicate(_entries,_parent,name)){showMessage(context,'That name already exists.');return;}
    await _save([..._entries,LibraryEntry(id:_id(),parent:_parent,name:name,added:DateTime.now().millisecondsSinceEpoch)]);
  });
  Future<List<Map>> _pick({bool folder=false,bool multiple=true}) async =>
    (await StudioFiles.channel.invokeListMethod<dynamic>(folder?'linkFolder':'linkPdfs',{'multiple':multiple})??[]).cast<Map>();
  Future<void> _add({bool folder=false})=>_run(()async{
    final rows=await _pick(folder:folder);
    if(!_active||rows.isEmpty)return;
    final next=[..._entries];final now=DateTime.now().millisecondsSinceEpoch;
    for(final row in rows){
      var dest=_parent;
      for(final part in (row['parents'] as List? ?? [])){
        final name=part.toString();
        final matches=next.where((e)=>e.folder&&e.parent==dest&&e.name.toLowerCase()==name.toLowerCase());
        if(matches.isNotEmpty){dest=matches.first.id;}
        else{final id=_id();next.add(LibraryEntry(id:id,parent:dest,name:name,added:now));dest=id;}
      }
      final uri=row['uri'] as String;
      if(next.any((e)=>e.parent==dest&&e.uri==uri))continue;
      next.add(LibraryEntry(id:_id(),parent:dest,name:row['name'] as String,uri:uri,
        size:(row['size'] as num?)?.toInt()??0,added:now));
    }
    if(next.length!=_entries.length)await _save(next);
  });
  Future<void> _rename(LibraryEntry e)=>_run(()async{
    final name=await _name('Rename',e.name);
    if(name==null||name==e.name||!_active)return;
    if(_duplicate(_entries,e.parent,name,except:e.id)){showMessage(context,'That name already exists.');return;}
    await _save([for(final item in _entries)item.id==e.id?e.copy(name:name):item]);
  });
  Future<void> _remove(List<LibraryEntry> entries)=>_run(()async{
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Remove from Library?'),
      content:const Text('Only folder and file references will be removed. Original device PDFs remain unchanged.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove'))]));
    if(yes!=true||!_active)return;
    final ids=<String>{};
    for(final e in entries){ids.addAll(libraryDescendants(_entries,e.id));}
    await _save(_entries.where((e)=>!ids.contains(e.id)).toList());
    if(_active&&ids.contains(_parent))setState(()=>_parent='');
  });
  Future<void> _move(List<LibraryEntry> entries,{bool copy=false})=>_run(()async{
    final excluded=<String>{};
    if(!copy)for(final e in entries){if(e.folder)excluded.addAll(libraryDescendants(_entries,e.id));}
    final dest=await showAppSelectSheet<String>(context:context,title:copy?'Add to another folder':'Move to folder',
      selected:null,options:[const SelectOption(value:'',label:'Library Space'),
      for(final f in _entries.where((e)=>e.folder&&!excluded.contains(e.id)))SelectOption(value:f.id,label:_path(f.id))]);
    if(dest==null||!_active)return;
    final next=[..._entries];
    for(final e in entries){
      if(e.parent==dest||e.folder&&copy)continue;
      if(entries.any((other)=>other.id!=e.id&&other.folder&&libraryDescendants(_entries,other.id).contains(e.id)))continue;
      if(e.uri!=null&&next.any((x)=>x.id!=e.id&&x.parent==dest&&x.uri==e.uri)){
        if(!copy)next.removeWhere((x)=>x.id==e.id);
        continue;
      }
      if(e.folder&&_duplicate(next,dest,e.name,except:e.id)){showMessage(context,'A folder with that name already exists.');return;}
      if(copy){next.add(e.copy(id:_id(),parent:dest));}
      else{final i=next.indexWhere((x)=>x.id==e.id);if(i>=0)next[i]=e.copy(parent:dest);}
    }
    await _save(next);
  });
  Future<void> _relink(LibraryEntry e)=>_run(()async{
    final rows=await _pick(multiple:false);
    if(rows.isEmpty||!_active)return;
    final row=rows.first;
    await _save([for(final x in _entries)x.id==e.id?e.copy(uri:row['uri'] as String,size:(row['size'] as num?)?.toInt()??0):x]);
  });
  Future<void> _open(LibraryEntry e) async {
    if(_busy||!_active)return;
    if(e.folder){_go(e.id);return;}
    String? path;
    setState(()=>_busy=true);
    try {
      path=await StudioFiles.channel.invokeMethod<String>('openLinkedPdf',{'uri':e.uri});
      if(path==null)throw StateError('File unavailable');
      if(!_active)return;
      await _save([for(final x in _entries)x.id==e.id?e.copy(opened:DateTime.now().millisecondsSinceEpoch):x]);
      if(!_active)return;
      setState(()=>_busy=false);
      final route=MaterialPageRoute<void>(builder:(_)=>PdfReaderScreen(
        note:PdfNote(id:'library-${e.id}',title:e.name),
        offlineService:widget.service,localFilePath:path,linkedDocument:true));
      await Navigator.of(context).push(route);
      await route.completed;
    } catch(_){
      if(_active){
        setState(()=>_busy=false);
        final locate=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('PDF unavailable'),content:const Text('The file may have moved, been removed, or lost access. Locate the original PDF again.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Locate file'))]));
        if(locate==true&&_active)await _relink(e);
      }
    }finally{
      if(path!=null){try{await StudioFiles.channel.invokeMethod<void>('releaseLinkedPdf',{'path':path});}catch(_){}}
      if(_active&&_busy)setState(()=>_busy=false);
    }
  }
  Future<void> _options(LibraryEntry e) async {
    if(_busy)return;
    final action=await showAppBottomSheet<String>(context:context,builder:(ctx)=>ListView(
      shrinkWrap:true,primary:true,padding:const EdgeInsets.fromLTRB(12,0,12,16),children:[
        SheetHeading(title:e.name,icon:e.folder?Icons.folder_outlined:Icons.picture_as_pdf_outlined),
        for(final (key,label,icon) in [
          ('open',e.folder?'Open folder':'Open PDF',Icons.open_in_new),
          ('rename','Rename',Icons.edit_outlined),('move','Move to folder',Icons.drive_file_move_outline),
          if(e.folder)('pin',e.pinned?'Unpin folder':'Pin folder',Icons.push_pin_outlined),
          if(!e.folder)...[('copy','Add to another folder',Icons.copy_outlined),('share','Share PDF',Icons.share_outlined),
            ('locate','Locate file',Icons.link),('info','File information',Icons.info_outline)],
          ('remove','Remove from Library',Icons.delete_outline),
        ])ListTile(leading:Icon(icon,color:key=='remove'?Theme.of(ctx).colorScheme.error:null),
          title:Text(label,style:materialListTitleStyle(ctx)),onTap:()=>Navigator.pop(ctx,key)),
      ]));
    if(!_active)return;
    switch(action){
      case 'open':await _open(e);break;
      case 'rename':await _rename(e);break;
      case 'move':await _move([e]);break;
      case 'copy':await _move([e],copy:true);break;
      case 'locate':await _relink(e);break;
      case 'remove':await _remove([e]);break;
      case 'pin':await _run(()=>_save([for(final x in _entries)x.id==e.id?e.copy(pinned:!e.pinned):x]));break;
      case 'share':await _run(()async{await StudioFiles.channel.invokeMethod<void>('shareLinkedPdf',{'uri':e.uri});});break;
      case 'info':await showAppBottomSheet<void>(context:context,builder:(ctx)=>Padding(
        padding:const EdgeInsets.fromLTRB(16,0,16,20),child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,spacing:10,children:[
          const SheetHeading(title:'File information',icon:Icons.info_outline),
          Text(e.name,style:materialListTitleStyle(ctx)),
          Text(e.size>0?formatFileSize(e.size):'Size unavailable'),Text(_path(e.parent)),
          const Text('Linked device PDF. No permanent copy is stored by NotesNav.'),
        ])));break;
      default:break;
    }
  }
  Widget _row(LibraryEntry e){
    final selected=_selected.contains(e.id);
    void select(){if(!_busy)setState((){if(!_selected.add(e.id))_selected.remove(e.id);});}
    final children=_children[e.id]??[];
    final subtitle=e.folder?'${children.where((x)=>x.folder).length} folders · ${children.where((x)=>!x.folder).length} PDFs':
      '${e.size>0?formatFileSize(e.size):'PDF'} · Linked file';
    return CompactNoteRow(
      leading:_selected.isNotEmpty?Checkbox(value:selected,onChanged:(_)=>select()):
        Icon(e.folder?Icons.folder_rounded:Icons.picture_as_pdf_rounded,color:e.folder?const Color(0xFFE7B85B):const Color(0xFFEF7777),size:28),
      title:e.name,subtitle:_query.isNotEmpty?'${_path(e.parent)} · $subtitle':subtitle,
      trailing:IconButton(tooltip:'File options',icon:Icon(e.pinned?Icons.push_pin_outlined:Icons.more_vert),
        onPressed:_busy?null:()=>_options(e)),
      onTap:()=>_selected.isNotEmpty?select():unawaited(_open(e)),onLongPress:select,
    );
  }
  @override
  Widget build(BuildContext context){
    if(_loading)return const Center(child:CircularProgressIndicator());
    if(_failed)return Center(child:TextButton(onPressed:()=>unawaited(_load()),child:const Text('Could not read Library Space. Retry')));
    final query=_query.trim().toLowerCase();
    final visible=(query.isEmpty?List<LibraryEntry>.of(_children[_parent]??[]):_entries.where((e)=>e.name.toLowerCase().contains(query)).toList());
    visible.sort((a,b){
      if(a.folder!=b.folder)return a.folder?-1:1;
      if(a.pinned!=b.pinned)return a.pinned?-1:1;
      final order=switch(_sort){'Size'=>b.size.compareTo(a.size),'Date added'=>b.added.compareTo(a.added),_=>a.name.toLowerCase().compareTo(b.name.toLowerCase())};
      return order==0?a.id.compareTo(b.id):order;
    });
    final recent=_entries.where((e)=>!e.folder&&e.opened>0).toList()..sort((a,b)=>b.opened.compareTo(a.opened));
    final selected=_entries.where((e)=>_selected.contains(e.id)).toList();
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,0,12,8),child:Column(spacing:8,children:[
        Row(spacing:8,children:[
          if(_parent.isNotEmpty)IconButton(tooltip:'Parent folder',onPressed:_busy?null:()=>_go(_byId[_parent]?.parent??''),icon:const Icon(Icons.arrow_upward)),
          Expanded(child:Text(_path(_parent),maxLines:1,overflow:TextOverflow.ellipsis,style:materialListTitleStyle(context))),
          PopupMenuButton<String>(tooltip:'Sort library',initialValue:_sort,onSelected:(v)=>setState(()=>_sort=v),
            itemBuilder:(_)=>[for(final v in ['Name','Size','Date added'])PopupMenuItem(value:v,child:Text(v))],icon:const Icon(Icons.sort)),
        ]),
        AppSearchField(hintText:'Search folders or PDFs...',compact:true,initialText:_query,syncInitialText:true,onChanged:(q)=>setState(()=>_query=q)),
        if(selected.isEmpty) Row(spacing:6,children:[
          Expanded(child:FilledButton.tonalIcon(style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:4)),
            onPressed:_busy?null:_newFolder,icon:const Icon(Icons.create_new_folder_outlined,size:18),label:const Text('New folder',maxLines:1,overflow:TextOverflow.ellipsis))),
          Expanded(child:FilledButton.tonalIcon(style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:4)),
            onPressed:_busy?null:()=>_add(),icon:const Icon(Icons.note_add_outlined,size:18),label:const Text('Add PDFs',maxLines:1,overflow:TextOverflow.ellipsis))),
          IconButton(tooltip:'Link device folder',onPressed:_busy?null:()=>_add(folder:true),icon:const Icon(Icons.drive_folder_upload_outlined)),
        ])else Row(children:[
          IconButton(onPressed:()=>setState(()=>_selected.clear()),icon:const Icon(Icons.close),tooltip:'Cancel selection'),
          Expanded(child:Text('${selected.length} selected')),
          IconButton(onPressed:_busy?null:()=>_move(selected),icon:const Icon(Icons.drive_file_move_outline),tooltip:'Move selected'),
          IconButton(onPressed:_busy?null:()=>_remove(selected),icon:const Icon(Icons.delete_outline),tooltip:'Remove selected'),
        ]),
        if(_busy)const LinearProgressIndicator(),
      ])),
      Expanded(child:Scrollbar(controller:_scroll,child:ListView.builder(
        controller:_scroll,padding:const EdgeInsets.fromLTRB(12,0,12,12),
        itemCount:visible.length+1+(query.isEmpty&&_parent.isEmpty&&recent.isNotEmpty?1:0),
        itemBuilder:(ctx,i){
          if(i==0)return Padding(padding:const EdgeInsets.only(bottom:8),child:
            visible.isEmpty?const SectionCard(icon:Icons.folder_open,title:'Library Space',children:[
              Text('Create a folder or add PDFs already on your device. Original files stay where they are.')
            ]):Row(children:[Expanded(child:Text(query.isEmpty?'Contents':'Search results',style:Theme.of(ctx).textTheme.titleMedium)),Text('${visible.length} items')]));
          if(i<=visible.length)return Card(margin:EdgeInsets.zero,child:_row(visible[i-1]));
          return Padding(padding:const EdgeInsets.only(top:12),child:SectionCard(icon:Icons.history,title:'Recent files',children:[
            SectionCardRows(children:[for(final e in recent.take(5))_row(e)])
          ]));
        },
      ))),
    ]);
  }
}
