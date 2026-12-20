import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/account_scope.dart';
import '../../models/note_models.dart';

class LibraryEntry {
  const LibraryEntry({required this.id, required this.parent, required this.name,
    this.uri, this.size = 0, this.added = 0, this.opened = 0, this.pinned = false,
    this.recentPinnedAt = 0, this.recentNote});
  final String id, parent, name;
  final String? uri;
  final PdfNote? recentNote;
  final int size, added, opened, recentPinnedAt;
  final bool pinned;
  bool get folder => uri == null;
  bool get isStudioPdf => (recentNote?.id ?? id).startsWith('studio-');
  bool get isPdfReference => uri?.startsWith('notesnav:space/') == true && recentNote != null;
  LibraryEntry copy({String? id, String? parent, String? name, String? uri,
    int? size, int? opened, bool? pinned, int? recentPinnedAt}) => LibraryEntry(
    id: id ?? this.id, parent: parent ?? this.parent, name: name ?? this.name,
    uri: uri ?? this.uri, size: size ?? this.size, added: added,
    opened: opened ?? this.opened, pinned: pinned ?? this.pinned,
    recentPinnedAt: recentPinnedAt ?? this.recentPinnedAt, recentNote: recentNote);
  Map<String, dynamic> toJson() => {'id':id,'parent':parent,'name':name,'uri':uri,
    'size':size,'added':added,'opened':opened,'pinned':pinned,'recentPinnedAt':recentPinnedAt,
    if (recentNote != null) 'recentNote': recentNote!.withoutPremiumDelivery().toJson()};
  factory LibraryEntry.fromJson(Map json) => LibraryEntry(
    id: json['id'] as String, parent: json['parent'] as String, name: json['name'] as String,
    uri: json['uri'] as String?, size: (json['size'] as num?)?.toInt() ?? 0,
    added: (json['added'] as num?)?.toInt() ?? 0, opened: (json['opened'] as num?)?.toInt() ?? 0,
    pinned: json['pinned'] == true,
    recentPinnedAt: (json['recentPinnedAt'] as num?)?.toInt() ?? 0,
    recentNote: json['recentNote'] is Map ? PdfNote.fromJson(Map<String, dynamic>.from(json['recentNote'] as Map)).withoutPremiumDelivery() : null);
}
class LibraryStore {
  LibraryStore(String? uid) : scope = accountStorageScope(uid);
  final String scope;
  String get key => 'notesnav_library_space_v1:$scope';
  static final _writes = <String, Future<void>>{};
  static final _revisions = <String, ValueNotifier<int>>{};
  ValueNotifier<int> get revision => _revisions.putIfAbsent(key, () => ValueNotifier(0));

  Future<List<LibraryEntry>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => LibraryEntry.fromJson(e as Map)).toList();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final previous = _writes[key] ?? Future<void>.value();
    final next = previous.then((_) => action());
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _writes[key] = tail;
    // Keep only in-flight writes. A completed Future must not survive into
    // another lifecycle/test zone or retain the previous operation's state.
    tail.then<void>((_) {
      if (identical(_writes[key], tail)) _writes.remove(key);
    });
    return next;
  }

  Future<void> _write(List<LibraryEntry> entries) async {
    if (!await (await SharedPreferences.getInstance()).setString(key,
        jsonEncode(entries.map((e) => e.toJson()).toList()))) {
      throw StateError('Could not save library.');
    }
  }

  Future<List<LibraryEntry>> save(List<LibraryEntry> entries, {List<LibraryEntry>? previous}) =>
    _serial(() async {
      final latest = await load();
      var next = entries;
      if (previous != null) {
        final before = {for (final e in previous) e.id: jsonEncode(e.toJson())};
        final after = {for (final e in entries) e.id: e};
        final merged = {for (final e in latest) e.id: e};
        for (final id in before.keys) {
          if (!after.containsKey(id)) merged.remove(id);
        }
        for (final e in entries) {
          if (before[e.id] != jsonEncode(e.toJson())) merged[e.id] = e;
        }
        next = merged.values.toList();
      }
      await _write(next);
      final remaining = next.map((e) => e.uri).toSet();
      final removed = latest.map((e) => e.uri).whereType<String>()
        .where((uri) => !remaining.contains(uri) && !uri.startsWith('notesnav:space/')).toSet().toList();
      if (removed.isNotEmpty) {
        try {
          await const MethodChannel('notesnav/library_share').invokeMethod<void>(
            'removeOwned', {'scope': scope, 'uris': removed});
        } catch (_) {}
      }
      return next;
    });

  Future<({List<LibraryEntry> entries, int added})> importShared({
    required String destination, required List<LibraryEntry> newFolders,
    required List<Map> files, required bool Function() active,
  }) => _serial(() async {
    if (!active()) throw StateError('Account changed.');
    final latest = await load();
    final next = [...latest];
    final mapped = <String,String>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    String resolve(String id) => mapped[id] ?? id;
    for (final folder in newFolders) {
      final parent = resolve(folder.parent);
      if (parent.isNotEmpty && !next.any((e) => e.folder && e.id == parent)) {
        throw StateError('Folder no longer exists.');
      }
      final existing = next.where((e) => e.parent == parent &&
        e.name.toLowerCase() == folder.name.toLowerCase()).firstOrNull;
      if (existing != null) {
        if (!existing.folder) throw StateError('A file already has that name.');
        mapped[folder.id] = existing.id;
      } else {
        next.add(folder.copy(parent: parent));
      }
    }
    final parent = resolve(destination);
    if (parent.isNotEmpty && !next.any((e) => e.folder && e.id == parent)) {
      throw StateError('Folder no longer exists.');
    }
    var added = 0;
    for (final file in files) {
      final uri = file['uri'] as String;
      if (next.any((e) => e.parent == parent && e.uri == uri)) continue;
      final original = file['name'] as String;
      var name = original, suffix = 2;
      while (next.any((e) => e.parent == parent && e.name.toLowerCase() == name.toLowerCase())) {
        final dot = original.lastIndexOf('.');
        final stem = dot > 0 ? original.substring(0,dot) : original;
        final extension = dot > 0 ? original.substring(dot) : '';
        name = '$stem (${suffix++})$extension';
      }
      next.add(LibraryEntry(id: 'share-${DateTime.now().microsecondsSinceEpoch}-$added',
        parent: parent, name: name, uri: uri, size: (file['size'] as num?)?.toInt() ?? 0,
        added: now, recentNote: file['note'] is PdfNote ? (file['note'] as PdfNote).withoutPremiumDelivery() : null));
      added++;
    }
    if (!active()) throw StateError('Account changed.');
    if (added > 0) {
      await _write(next);
      revision.value++;
    }
    return (entries: added > 0 ? next : latest, added: added);
  });
}
Set<String> libraryDescendants(List<LibraryEntry> entries, String id) {
  final result = <String>{id};
  final children = <String,List<String>>{};
  for (final e in entries) { (children[e.parent] ??= []).add(e.id); }
  final queue = <String>[id];
  for (var i = 0; i < queue.length; i++) {
    for (final child in children[queue[i]] ?? const <String>[]) {
      if (result.add(child)) queue.add(child);
    }
  }
  return result;
}
