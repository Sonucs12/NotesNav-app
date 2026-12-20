import 'dart:async';
import 'package:flutter/material.dart';
import '../../ui/widgets/confirm_dialog.dart';
import 'package:flutter/services.dart';
import '../../core/utils/file_size.dart';
import '../../services/offline_pdf_service.dart';
import 'library_pdf_open.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/youtube_lecture_action.dart';
import 'add_to_space.dart';
import '../../ui/widgets/app_file_search_page.dart';
import '../../ui/widgets/app_breadcrumbs.dart';
import '../../ui/screens/offline_screen.dart';
import '../../ui/widgets/app_segmented_tabs.dart';
import '../../ui/widgets/app_select.dart';
import '../../ui/widgets/app_form_field.dart';
import '../../ui/widgets/list_row_style.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/note_tile.dart';
import '../../ui/widgets/note_type_icon.dart';
import '../../ui/widgets/app_scrollbar.dart';
import 'library_recent_files_card.dart';
import '../../ui/widgets/ui_spacing.dart';
import '../pdf_studio/services/studio_files.dart';
import 'library_store.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.service, required this.offline,
    this.initialEntry, this.initialOptions = false, this.onEntriesChanged, this.onOpenReference});
  final OfflinePdfService service;
  final OfflineScreen offline;
  final Future<void> Function(LibraryEntry)? onOpenReference;
  final String? initialEntry;
  final bool initialOptions;
  final ValueChanged<List<LibraryEntry>>? onEntriesChanged;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}
class _LibraryScreenState extends State<LibraryScreen> {
  late final _pages = PageController(initialPage: _index);
  final _offlineKey = GlobalKey<OfflineScreenState>();
  final _spaceKey = GlobalKey<_LibrarySpaceState>();
  late int _index = widget.initialEntry == null ? 0 : 1;
  bool _spaceCanBack = false;
  int _selectionCount = 0, _selectionTotal = 0;
  bool get _selecting => _index == 1 && _selectionCount > 0;

  void _back() {
    if (_index == 1 && _spaceKey.currentState?.backWithinSpace() == true) return;
    Navigator.of(context).maybePop();
  }

  @override
  void dispose() { _pages.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _index != 1 || !_spaceCanBack,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _index == 1) _spaceKey.currentState?.backWithinSpace();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        title: Text(_selecting ? '$_selectionCount/$_selectionTotal' : 'Library', style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontSize: 20, color: Theme.of(context).colorScheme.onSurface)),
        actions: [
          if (_selecting)
            Checkbox(value: _selectionCount == _selectionTotal,
              onChanged: (_) => _spaceKey.currentState?.toggleAll(),
              semanticLabel: 'Select all')
          else ...[
          IconButton(tooltip: 'Search files', icon: const Icon(Icons.search),
            onPressed: () {
              if (_index == 0) { _offlineKey.currentState?.openSearch(active: widget.service.active); }
              else { _spaceKey.currentState?.openSearch(); }
            }),
          if (_index == 1) ...[
            IconButton(tooltip: 'Add to Library', icon: const Icon(Icons.add),
              onPressed: () => _spaceKey.currentState?.showAddSheet()),
            IconButton(tooltip: 'Sort library', icon: const Icon(Icons.more_vert),
              onPressed: () => _spaceKey.currentState?.showSortSheet()),
          ],
          ],
        ],
      ),
      body: Column(children: [
        Padding(padding: UiSpacing.page, child: AppSegmentedTabs<int>(
          items: const [AppTabItem(value:0,label:'Offline'),AppTabItem(value:1,label:'Library Space')],
          selected:_index, onChanged:(i) { if (!_selecting) _pages.animateToPage(i,
            duration: MediaQuery.disableAnimationsOf(context) ? const Duration(milliseconds:1) : const Duration(milliseconds:260),
            curve: Curves.easeOutCubic); })),
        Expanded(child: PageView(controller:_pages,
          physics: _selecting ? const NeverScrollableScrollPhysics() : null, onPageChanged:(i)=>setState(()=>_index=i),
          children:[
            _KeepPage(child: OfflineScreen(key: _offlineKey, items: widget.offline.items,
              onOpenOffline: widget.offline.onOpenOffline, onRemoveOffline: widget.offline.onRemoveOffline,
              reload: widget.offline.reload, active: widget.service.active, service: widget.service)),
            _KeepPage(child: LibrarySpace(key: _spaceKey, service:widget.service,
              onOpenReference: widget.onOpenReference,
              initialEntry: widget.initialEntry, initialOptions: widget.initialOptions,
              onEntriesChanged: widget.onEntriesChanged,
              onSelectionChanged: (count, total) {
                if (mounted && (_selectionCount != count || _selectionTotal != total)) {
                  setState(() { _selectionCount = count; _selectionTotal = total; });
                }
              },
              onBackStateChanged: (value) {
                if (mounted && _spaceCanBack != value) setState(() => _spaceCanBack = value);
              })),
          ])),
      ]),
    ),
  );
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
  const LibrarySpace({super.key, required this.service, this.onBackStateChanged,
    this.onSelectionChanged, this.onEntriesChanged, this.initialEntry, this.initialOptions = false, this.onOpenReference});
  final OfflinePdfService service;
  final Future<void> Function(LibraryEntry)? onOpenReference;
  final ValueChanged<bool>? onBackStateChanged;
  final void Function(int, int)? onSelectionChanged;
  final ValueChanged<List<LibraryEntry>>? onEntriesChanged;
  final String? initialEntry;
  final bool initialOptions;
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
  String _parent = '', _sort = 'Name';
  bool _ascending = true;
  String _filter = 'All files';
  bool _loading = true, _busy = false, _failed = false;
  bool _initialHandled = false;
  bool _externalChange = false;
  int _seq=0;
  bool get _active => mounted && widget.service.active.value;
  String _id()=>'${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
  @override
  void initState(){
    super.initState();
    _store.revision.addListener(_onExternalChange);
    _load();
  }
  void _onExternalChange() {
    if (!_active) return;
    if (_busy || _loading) { _externalChange = true; return; }
    unawaited(_load());
  }
  void _reloadExternal() {
    if (_externalChange && _active && !_busy && !_loading) {
      _externalChange = false;
      unawaited(_load());
    }
  }
  @override
  void dispose(){_store.revision.removeListener(_onExternalChange);_scroll.dispose();super.dispose();}
  void _index(){
    _byId = {for(final e in _entries)e.id:e};
    _children = {};
    for(final e in _entries){(_children[e.parent]??=[]).add(e);}
  }
  Future<void> _load() async {
    try {
      final entries = await _store.load();
      if(_active) {
        setState((){_entries=entries;_index();_loading=false;_failed=false;
          if (_parent.isNotEmpty && !_byId.containsKey(_parent)) _parent='';
          _selected.removeWhere((id) => !_byId.containsKey(id));});
        _notifyBack();
        _reloadExternal();
        if (!_initialHandled && widget.initialEntry != null) {
          _initialHandled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_active) return;
            final entry = _byId[widget.initialEntry];
            if (entry == null) return;
            if (widget.initialOptions) { unawaited(_options(entry, recent: true)); }
            else { unawaited(_open(entry)); }
          });
        }
      }
    } catch(_){if(_active)setState((){_loading=false;_failed=true;});}
  }
  Future<void> _run(Future<void> Function() action) async {
    if(!_active||_busy||_loading||_failed)return;
    setState(()=>_busy=true);
    try {await action();}
    catch(e){if(_active)showError(context,e,fallback:'Could not complete the library action.');}
    finally{if(_active){setState(()=>_busy=false);_reloadExternal();}}
  }
  Future<void> _save(List<LibraryEntry> next, {bool clearSelection = true}) async {
    if(!_active)return;
    final saved = await _store.save(next, previous: _entries);
    if(_active){
      setState((){_entries=saved;_index();if (clearSelection) _selected.clear();});
      _notifyBack();
      widget.onEntriesChanged?.call(List.unmodifiable(saved));
    }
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
    setState((){_parent=id;_selected.clear();});
    _notifyBack();
    if(_scroll.hasClients)_scroll.jumpTo(0);
  }
  void _notifyBack() {
    widget.onBackStateChanged?.call(_parent.isNotEmpty || _selected.isNotEmpty);
    widget.onSelectionChanged?.call(_selected.length, _visibleEntries().length);
  }

  void toggleAll() {
    if (_busy) return;
    final visible = _visibleEntries();
    setState(() {
      if (_selected.length == visible.length) { _selected.clear(); }
      else { _selected..clear()..addAll(visible.map((e) => e.id)); }
    });
    _notifyBack();
  }

  bool backWithinSpace() {
    if (_selected.isNotEmpty) {
      setState(() => _selected.clear());
      _notifyBack();
      return true;
    }
    if (_parent.isEmpty) return false;
    if (!_busy) _go(_byId[_parent]?.parent ?? '');
    return true;
  }

  List<({String id, String label})> get _crumbs {
    final parts = <({String id, String label})>[];
    final seen = <String>{};
    var id = _parent;
    while (id.isNotEmpty && seen.add(id)) {
      final entry = _byId[id];
      if (entry == null) break;
      parts.add((id: id, label: entry.name));
      id = entry.parent;
    }
    return [(id: '', label: 'Library Space'), ...parts.reversed];
  }

  Future<void> showAddSheet() async {
    if (!_active || _busy || _loading || _failed) return;
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: 'Add to Library', icon: Icons.add_circle_outline,
        children: [
        AppSheetActionRow(icon: Icons.create_new_folder_outlined, title: 'New folder', onTap: () => Navigator.pop(ctx, 'folder')),
        AppSheetActionRow(icon: Icons.note_add_outlined, title: 'Add files', onTap: () => Navigator.pop(ctx, 'files')),
        AppSheetActionRow(icon: Icons.drive_folder_upload_outlined, title: 'Select folder from device', onTap: () => Navigator.pop(ctx, 'device')),
      ]));
    if (!_active) return;
    if (action == 'folder') await _newFolder();
    if (action == 'files') await _add();
    if (action == 'device') await _add(folder: true);
  }

  Future<void> showSortSheet() async {
    if (!_active || _busy || _loading || _failed) return;
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: 'Sort & filter', icon: Icons.sort, children: [
        for (final (name, icon) in [('Name', Icons.sort_by_alpha), ('Size', Icons.storage_outlined), ('Date added', Icons.calendar_today_outlined)])
          AppSheetActionRow(icon: icon, title: name,
            trailing: _sort == name ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary) : null,
            onTap: () => Navigator.pop(ctx, 'sort:$name')),
        const Divider(),
        for (final (name, value) in [('Ascending', true), ('Descending', false)])
          AppSheetActionRow(title: name,
            icon: value ? Icons.arrow_upward : Icons.arrow_downward,
            trailing: _ascending == value ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, value ? 'asc' : 'desc')),
        const Divider(),
        for (final name in ['All files', 'Folders only', 'PDFs only'])
          AppSheetActionRow(title: name,
            icon: name == 'Folders only' ? Icons.folder_outlined : name == 'PDFs only' ? Icons.picture_as_pdf_outlined : Icons.list,
            trailing: _filter == name ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(ctx, 'filter:$name')),
      ]));
    if (!_active || action == null) return;
    setState(() {
      if (action.startsWith('sort:')) { _sort = action.substring(5); _ascending = _sort == 'Name'; }
      else if (action.startsWith('filter:')) { _filter = action.substring(7); }
      else { _ascending = action == 'asc'; }
    });
  }

  Future<void> openSearch() async {
    if (!_active || _busy || _loading || _failed) return;
    final result = await Navigator.of(context).push<({LibraryEntry item, bool options})>(MaterialPageRoute(
      builder: (_) => AppFileSearchPage<LibraryEntry>(
        items: List.unmodifiable(_entries), active: widget.service.active,
        matches: (item, query) => item.name.toLowerCase().contains(query),
        rowBuilder: (ctx, item) => _row(item, search: true,
          onOpen: () => Navigator.pop(ctx, (item: item, options: false)),
          onOptions: () => Navigator.pop(ctx, (item: item, options: true))),
      ),
    ));
    if (!_active || result == null) return;
    final entry = _byId[result.item.id];
    if (entry == null) return;
    if (result.options) { await _options(entry); } else { await _open(entry); }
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
    final yes = await showConfirmDialog(context: context,
      title: 'Remove from Library?',
      message: 'Original device PDFs remain unchanged. Imported local copies are deleted when their last Space reference is removed.',
      confirmLabel: 'Remove', destructive: true);
    if(yes!=true||!_active)return;
    final ids=<String>{};
    for(final e in entries){ids.addAll(libraryDescendants(_entries,e.id));}
    await _save(_entries.where((e)=>!ids.contains(e.id)).toList());
    if(_active&&ids.contains(_parent)){setState(()=>_parent='');_notifyBack();}
  });
  Future<void> _move(List<LibraryEntry> entries,{bool copy=false})=>_run(()async{
    final excluded=<String>{};
    for(final e in entries){if(e.folder)excluded.addAll(libraryDescendants(_entries,e.id));}
    final dest=await showAppSelectSheet<String>(context:context,title:copy?'Add to another folder':'Move to folder',
      selected:null,options:[const SelectOption(value:'',label:'Library Space'),
      for(final f in _entries.where((e)=>e.folder&&!excluded.contains(e.id)))SelectOption(value:f.id,label:_path(f.id))]);
    if(dest==null||!_active)return;
    final next=[..._entries];
    for(final e in entries){
      if(e.parent==dest)continue;
      if(entries.any((other)=>other.id!=e.id&&other.folder&&libraryDescendants(_entries,other.id).contains(e.id)))continue;
      if(e.uri!=null&&next.any((x)=>x.id!=e.id&&x.parent==dest&&x.uri==e.uri)){
        if(!copy)next.removeWhere((x)=>x.id==e.id);
        continue;
      }
      if(e.folder&&_duplicate(next,dest,e.name,except:e.id)){showMessage(context,'A folder with that name already exists.');return;}
      if(copy){
        void copyTree(LibraryEntry entry, String parent) {
          final id = _id();
          next.add(entry.copy(id: id, parent: parent, opened: 0, recentPinnedAt: 0));
          if (entry.folder) {
            for (final child in _children[entry.id] ?? const <LibraryEntry>[]) {
              copyTree(child, id);
            }
          }
        }
        copyTree(e, dest);
      }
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
    if (_busy || !_active) return;
    if (e.folder) { _go(e.id); return; }
    if (e.isPdfReference) {
      final open = widget.onOpenReference;
      if (open == null) { showMessage(context, 'Reopen Library from NotesNav to open this PDF.'); return; }
      await _run(() => open(e));
      return;
    }
    setState(() => _busy = true);
    try {
      await openLibraryPdf(context: context, service: widget.service, entry: e,
        isActive: () => _active,
        onOpened: (time) => _save([for (final x in _entries)
          x.id == e.id ? x.copy(opened: time) : x], clearSelection: false),
        onLocate: () async {
          if (!_active) return;
          setState(() => _busy = false);
          await _relink(e);
        });
    } catch (error) {
      if (_active) showError(context, error, fallback: 'Could not open the PDF.');
    } finally {
      if (_active && _busy) setState(() => _busy = false);
      _reloadExternal();
    }
  }
  Future<void> _options(LibraryEntry e, {bool recent = false}) async {
    if(_busy)return;
    final action=await showAppBottomSheet<String>(context:context,builder:(ctx)=>AppSheetMenu(
      title: e.name, icon: e.folder ? Icons.folder_outlined : Icons.picture_as_pdf_outlined, children:[
        for(final (key,label,icon) in [
          ('open',e.folder?'Open folder':'Open PDF',Icons.open_in_new),
          if(!e.folder) ('space', addToSpaceLabel, addToSpaceIcon),
          if(e.isPdfReference && canShowYoutubeLectures(e.recentNote!)) ('youtube', youtubeLectureLabel, youtubeLectureIcon),
          ('rename','Rename',Icons.edit_outlined),('move','Move to folder',Icons.drive_file_move_outline),
          if(e.folder)('pin',e.pinned?'Unpin folder':'Pin folder',Icons.push_pin_outlined),
          if(recent && !e.folder)('recentPin', e.recentPinnedAt > 0 ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
          if(!e.folder && !e.isPdfReference)...[('share','Share PDF',Icons.share_outlined),('locate','Locate file',Icons.link)],
          if(!e.folder) ('info','File information',Icons.info_outline),
          ('remove','Remove from Library',Icons.delete_outline),
        ])AppSheetActionRow(icon: icon, title: label, destructive: key == 'remove',
          leadingWidget: key == 'youtube' ? const YoutubeLogo() : null,
          onTap: () => Navigator.pop(ctx, key)),
      ]));
    if(!_active)return;
    switch(action){
      case 'open':await _open(e);break;
      case 'space':await _run(() => addLibraryEntryToSpace(context, widget.service, e));break;
      case 'youtube':await openYoutubeLectures(context, title: e.name, subject: e.recentNote?.subjectName, isPyq: e.recentNote?.isPyq ?? false);break;
      case 'rename':await _rename(e);break;
      case 'move':await _move([e]);break;
      case 'copy':await _move([e],copy:true);break;
      case 'locate':await _relink(e);break;
      case 'remove':await _remove([e]);break;
      case 'pin':await _run(()=>_save([for(final x in _entries)x.id==e.id?e.copy(pinned:!e.pinned):x]));break;
      case 'recentPin':
        await _run(() => _save([for (final x in _entries) x.id == e.id
          ? x.copy(recentPinnedAt: x.recentPinnedAt > 0 ? 0 : DateTime.now().microsecondsSinceEpoch) : x],
          clearSelection: false));
        break;
      case 'share':await _run(()async{await StudioFiles.channel.invokeMethod<void>('shareLinkedPdf',{'uri':e.uri});});break;
      case 'info':await showAppBottomSheet<void>(context:context,builder:(ctx)=>AppSheetMenu(
        title: 'File information', icon: Icons.info_outline, children: [
          AppSheetDetailRow(label: 'Title', value: e.name),
          AppSheetDetailRow(label: 'Size', value: e.size > 0 ? formatFileSize(e.size) : 'Unavailable'),
          AppSheetDetailRow(label: 'Folder', value: _path(e.parent)),
          AppSheetDetailRow(label: 'Storage', value: e.isPdfReference ? 'NotesNav PDF reference. No duplicate file is stored.' : 'Linked device PDF. No permanent copy is stored by NotesNav.'),
        ]));break;
      default:break;
    }
  }
  Widget _row(LibraryEntry e, {bool search = false, VoidCallback? onOpen, VoidCallback? onOptions}){
    final selected = _selected.contains(e.id);
    void select(){
      if (!_busy) {
        setState(() { if (!_selected.add(e.id)) _selected.remove(e.id); });
        _notifyBack();
      }
    }
    final date = e.added > 0
        ? MaterialLocalizations.of(context).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(e.added).toLocal())
        : 'Date unavailable';
    final subtitle = e.folder ? date : e.size > 0 ? formatFileSize(e.size) : 'Size unavailable';
    return CompactNoteRow(
      isPdf: !e.folder,
      leading: e.folder ? const Icon(Icons.folder_rounded, color: Color(0xFFE7B85B), size: 28) : const NoteTypeIcon.pdf(),
      title: e.name, subtitle: search ? '${_path(e.parent)} · $subtitle' : subtitle,
      trailing: !search && _selected.isNotEmpty
        ? Checkbox(value: selected, onChanged: _busy ? null : (_) => select(), semanticLabel: 'Select ${e.name}')
        : IconButton(tooltip:'File options',icon:Icon(e.pinned?Icons.push_pin_outlined:Icons.more_vert),
          onPressed: _busy ? null : onOptions ?? ()=>_options(e)),
      onTap: onOpen ?? ()=>_selected.isNotEmpty?select():unawaited(_open(e)),
      onLongPress: search ? null : select,
    );
  }
  List<LibraryEntry> _visibleEntries() {
    final visible = (_children[_parent] ?? const <LibraryEntry>[]).where((e) =>
      _filter == 'All files' || (_filter == 'Folders only' ? e.folder : !e.folder)).toList();
    visible.sort((a,b){
      if(a.folder!=b.folder)return a.folder?-1:1;
      if(a.pinned!=b.pinned)return a.pinned?-1:1;
      final order=switch(_sort){'Size'=>a.size.compareTo(b.size),'Date added'=>a.added.compareTo(b.added),_=>a.name.toLowerCase().compareTo(b.name.toLowerCase())};
      return order==0?a.id.compareTo(b.id):(_ascending ? order : -order);
    });
    return visible;
  }

  Future<void> _shareSelected(List<LibraryEntry> entries) => _run(() async {
    await StudioFiles.channel.invokeMethod<void>('shareLinkedPdfs',
      {'uris': entries.map((e) => e.uri!).toSet().toList()});
  });

  Future<void> _selectionMore(List<LibraryEntry> entries) async {
    if (_busy) return;
    if (entries.length == 1) { await _options(entries.single); return; }
    final choice = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: '${entries.length} selected', children: [
        AppSheetActionRow(icon: Icons.copy_outlined, title: 'Copy names', onTap: () => Navigator.pop(ctx, 'names')),
        AppSheetActionRow(icon: Icons.select_all, title: 'Select all', onTap: () => Navigator.pop(ctx, 'all')),
      ]));
    if (!_active) return;
    if (choice == 'names') {
      await Clipboard.setData(ClipboardData(text: entries.map((e) => e.name).join('\n')));
      if (_active) showMessage(context, 'Names copied.');
    } else if (choice == 'all' && _selected.length != _visibleEntries().length) { toggleAll(); }
  }

  @override
  Widget build(BuildContext context){
    if(_loading)return const Center(child:CircularProgressIndicator());
    if(_failed)return Center(child:TextButton(onPressed:()=>unawaited(_load()),child:const Text('Could not read Library Space. Retry')));
    final visible = _visibleEntries();
    final recent = libraryRecentFiles(_entries);
    final selected=_entries.where((e)=>_selected.contains(e.id)).toList();
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,0,12,8),child:Column(spacing:8,children:[
        AppBreadcrumbs(items: _crumbs, onSelected: _go),
      ])),
      Expanded(child: visible.isEmpty && !(_parent.isEmpty && _filter == 'All files' && recent.isNotEmpty)
        ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
            mainAxisSize: MainAxisSize.min, spacing: 10, children: [
              Icon(Icons.folder_open_outlined, size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
              Text(_filter != 'All files' ? 'No matching files' : 'No files', style: Theme.of(context).textTheme.titleMedium),
              if (_parent.isEmpty && _filter == 'All files')
                const Text('Tap + to add folders or PDFs.', textAlign: TextAlign.center),
            ])))
        : AppScrollbar(controller:_scroll,child:ListView.builder(
          controller:_scroll,padding:const EdgeInsets.fromLTRB(12,0,12,12),
          itemCount:visible.length+(_parent.isEmpty&&_filter=='All files'&&recent.isNotEmpty?1:0),
          itemBuilder:(ctx,i){
            if(i<visible.length)return Material(color: Colors.transparent, child:_row(visible[i]));
            return Padding(padding:const EdgeInsets.only(top:12),child:LibraryRecentFilesCard(
              key: const PageStorageKey('library-recent-files'), entries: recent,
              initiallyExpanded: false, onOpen: _open, onOptions: (e) => _options(e, recent: true)));
          },
        ))),
      if (selected.isNotEmpty) Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SafeArea(top: false, child: Row(children: [
          _LibrarySelectionAction(icon: Icons.share_outlined, title: 'Share',
            onTap: _busy || selected.any((e) => e.folder) ? null : () => _shareSelected(selected)),
          _LibrarySelectionAction(icon: Icons.copy_outlined, title: 'Copy',
            onTap: _busy ? null : () => _move(selected, copy: true)),
          _LibrarySelectionAction(icon: Icons.delete_outline, title: 'Remove',
            onTap: _busy ? null : () => _remove(selected)),
          _LibrarySelectionAction(icon: Icons.drive_file_move_outline, title: 'Move',
            onTap: _busy ? null : () => _move(selected)),
          _LibrarySelectionAction(icon: Icons.more_vert, title: 'More',
            onTap: _busy ? null : () => _selectionMore(selected)),
        ])),
      ),
    ]);
  }
}

class _LibrarySelectionAction extends StatelessWidget {
  const _LibrarySelectionAction({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant.withValues(alpha: onTap == null ? .38 : 1);
    return Expanded(child: InkWell(onTap: onTap, child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10), child: Column(mainAxisSize: MainAxisSize.min, spacing: 4,
        children: [Icon(icon, color: color, size: 23), Text(title, maxLines: 1,
          style: theme.textTheme.labelMedium?.copyWith(color: color))]),
    )));
  }
}
