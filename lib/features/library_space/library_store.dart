import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/account_scope.dart';

class LibraryEntry {
  const LibraryEntry({required this.id, required this.parent, required this.name,
    this.uri, this.size = 0, this.added = 0, this.opened = 0, this.pinned = false,
    this.recentPinnedAt = 0});
  final String id, parent, name;
  final String? uri;
  final int size, added, opened, recentPinnedAt;
  final bool pinned;
  bool get folder => uri == null;
  LibraryEntry copy({String? id, String? parent, String? name, String? uri,
    int? size, int? opened, bool? pinned, int? recentPinnedAt}) => LibraryEntry(
    id: id ?? this.id, parent: parent ?? this.parent, name: name ?? this.name,
    uri: uri ?? this.uri, size: size ?? this.size, added: added,
    opened: opened ?? this.opened, pinned: pinned ?? this.pinned,
    recentPinnedAt: recentPinnedAt ?? this.recentPinnedAt);
  Map<String, dynamic> toJson() => {'id':id,'parent':parent,'name':name,'uri':uri,
    'size':size,'added':added,'opened':opened,'pinned':pinned,'recentPinnedAt':recentPinnedAt};
  factory LibraryEntry.fromJson(Map json) => LibraryEntry(
    id: json['id'] as String, parent: json['parent'] as String, name: json['name'] as String,
    uri: json['uri'] as String?, size: (json['size'] as num?)?.toInt() ?? 0,
    added: (json['added'] as num?)?.toInt() ?? 0, opened: (json['opened'] as num?)?.toInt() ?? 0,
    pinned: json['pinned'] == true,
    recentPinnedAt: (json['recentPinnedAt'] as num?)?.toInt() ?? 0);
}
class LibraryStore {
  LibraryStore(String? uid) : key = 'notesnav_library_space_v1:${accountStorageScope(uid)}';
  final String key;
  Future<List<LibraryEntry>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => LibraryEntry.fromJson(e as Map)).toList();
  }
  Future<void> save(List<LibraryEntry> entries) async {
    if (!await (await SharedPreferences.getInstance()).setString(key,
      jsonEncode(entries.map((e) => e.toJson()).toList()))) throw StateError('Could not save library.');
  }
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
