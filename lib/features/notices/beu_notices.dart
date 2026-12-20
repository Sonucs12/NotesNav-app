import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/settings_detail_row.dart';

const _asset = 'assets/beu/notices.json';
const _feed = 'https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/$_asset';
const _channel = MethodChannel('notesnav/beu');

class BeuNotice {
  BeuNotice(Map<String, dynamic> data)
      : title = data['title'] as String, date = data['date'] as String,
        id = data['id'] as String, revision = data['revision'] as String,
        revised = data['revised'] == true, version = data['version'] as int,
        uri = Uri.parse(data['url'] as String) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty ||
        !const {'beu-bih.ac.in', 'www.beu-bih.ac.in', 'results.beup.ac.in'}.contains(uri.host) ||
        title.trim().isEmpty || id.isEmpty || revision.isEmpty) {
      throw const FormatException('Invalid official notice');
    }
  }
  final String title, date, id, revision;
  final Uri uri;
  final bool revised;
  final int version;
  String get key => '$id:$revision';
  bool get pdf => uri.path.toLowerCase().endsWith('.pdf');
  late final String category = _category(title.toLowerCase());

  static String _category(String text) {
    if (text.contains('tender')) return 'Tenders';
    if (text.contains('scholarship')) return 'Scholarships';
    if (text.contains('result')) return 'Results';
    if (RegExp(r'registration|admission|form fill').hasMatch(text)) return 'Registration';
    if (RegExp(r'exam|admit card|practical').hasMatch(text)) return 'Exams';
    return 'Academic';
  }
}

List<BeuNotice> parseNotices(String raw) {
  final rows = (jsonDecode(raw) as Map)['items'] as List;
  if (rows.isEmpty) throw const FormatException('Empty feed');
  return rows.map((row) => BeuNotice(row as Map<String, dynamic>)).toList();
}

class BeuInbox extends ChangeNotifier with WidgetsBindingObserver {
  BeuInbox._();
  static final instance = BeuInbox._();
  final unread = ValueNotifier(0);
  final alerts = ValueNotifier(false);
  Set<String> _seen = {};
  List<BeuNotice> items = [];
  DateTime? checked;
  bool loading = false, failed = false, allowed = true;
  Future<void>? _setup;
  Future<void>? _fetch;
  bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool isNew(BeuNotice n) => !_seen.contains(n.key);

  Future<void> start() => _setup ??= _init();

  Future<void> _init() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = (prefs.getStringList('beu.read') ?? []).toSet();
      final last = prefs.getInt('beu.checked');
      if (last != null) checked = DateTime.fromMillisecondsSinceEpoch(last);
      final seed = await rootBundle.loadString(_asset);
      try {
        items = await compute(parseNotices, prefs.getString('beu.feed') ?? seed);
      } catch (_) {
        items = await compute(parseNotices, seed);
      }
      if (!prefs.containsKey('beu.read')) {
        _seen = items.map((n) => n.key).toSet();
        await prefs.setStringList('beu.read', _seen.toList());
      }
      _notify();
    } catch (_) {
      failed = true;
      notifyListeners();
    }
    unawaited(settings());
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(settings());
      unawaited(refresh());
    }
  }

  void _notify() {
    unread.value = items.where(isNew).length;
    notifyListeners();
  }

  Future<void> read([BeuNotice? notice]) async {
    if (notice == null) {
      _seen = items.map((n) => n.key).toSet();
    } else {
      _seen.add(notice.key);
    }
    _notify();
    if (android && items.isNotEmpty && !items.any((n) => n.version == items.first.version && isNew(n))) {
      unawaited(settings(acknowledge: true));
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('beu.read', _seen.toList());
  }

  Future<void> refresh({bool force = false}) {
    if (!force && items.isNotEmpty && checked != null &&
        DateTime.now().difference(checked!) < const Duration(minutes: 30)) {
      return Future.value();
    }
    return _fetch ??= _download().whenComplete(() { _fetch = null; });
  }

  Future<void> _download() async {
    loading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final etag = prefs.getString('beu.etag');
      final response = await http.get(Uri.parse(_feed), headers: {
        if (etag != null && items.isNotEmpty) 'If-None-Match': etag,
      }).timeout(const Duration(seconds: 14));
      if (response.statusCode == 200) {
        final raw = utf8.decode(response.bodyBytes);
        final next = await compute(parseNotices, raw);
        if (items.isEmpty || next.first.version >= items.first.version) {
          items = next;
          await prefs.setString('beu.feed', raw);
          if (response.headers['etag'] != null) {
            await prefs.setString('beu.etag', response.headers['etag']!);
          }
        }
      } else if (response.statusCode != 304) {
        throw const FormatException('Notice service unavailable');
      }
      checked = DateTime.now();
      await prefs.setInt('beu.checked', checked!.millisecondsSinceEpoch);
      failed = false;
    } catch (_) {
      failed = true;
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<bool> settings({bool? enable, bool open = false, bool acknowledge = false}) async {
    if (!android) return false;
    try {
      final data = await _channel.invokeMapMethod<String, bool>(
        acknowledge ? 'read' : open ? 'settings' : enable == null ? 'status' : 'set',
        {'enabled': enable, 'version': items.isEmpty ? 1 : items.first.version});
      alerts.value = data?['enabled'] == true;
      allowed = data?['allowed'] == true;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }
}

class BeuBell extends StatelessWidget {
  const BeuBell({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: BeuInbox.instance.unread, builder: (_, count, __) => IconButton(
      tooltip: 'BEU notices', onPressed: onTap,
      icon: Badge.count(count: count, isLabelVisible: count > 0,
        child: const Icon(Icons.notifications_rounded)),
    ));
}

class BeuNoticesScreen extends StatefulWidget {
  const BeuNoticesScreen({super.key, required this.openPdf});
  final ValueChanged<PdfNote> openPdf;
  @override
  State<BeuNoticesScreen> createState() => _BeuNoticesScreenState();
}

class _BeuNoticesScreenState extends State<BeuNoticesScreen> {
  final inbox = BeuInbox.instance;
  String category = 'All';
  String query = '';
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await inbox.start();
    await inbox.refresh(force: true);
  }

  Future<void> _open(BeuNotice item) async {
    if (item.pdf) {
      widget.openPdf(PdfNote(id: 'beu-${item.key.replaceAll(':', '-')}',
        title: item.title, filePath: item.uri.toString(), subjectId: 'external-web',
        subjectName: 'BEU notices', semesterId: 'external', semesterName: 'BEU'));
    } else {
      try {
        if (!await launchUrl(item.uri, mode: LaunchMode.externalApplication)) throw Exception();
      } catch (_) {
        if (mounted) showMessage(context, 'Could not open the BEU link.', error: true);
        return;
      }
    }
    await inbox.read(item);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('BEU notices'), actions: [
      IconButton(tooltip: 'Mark all as read', icon: const Icon(Icons.done_all_rounded),
        onPressed: () => inbox.read()),
    ]),
    body: SafeArea(top: false, child: ListenableBuilder(listenable: inbox, builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final rows = inbox.items.where((n) => (category == 'All' || category == n.category) &&
        n.title.toLowerCase().contains(query)).toList();
      final checked = inbox.checked?.toLocal();
      final local = MaterialLocalizations.of(context);
      return RefreshIndicator(onRefresh: () => inbox.refresh(force: true),
        child: ListView.builder(physics: const AlwaysScrollableScrollPhysics(),
          itemCount: 1 + (rows.isEmpty ? 1 : rows.length),
          itemBuilder: (context, index) {
            if (index == 0) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (inbox.loading) const LinearProgressIndicator(),
              Padding(padding: const EdgeInsets.all(14), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  if (inbox.android) SettingsDetailRow(title: 'BEU alerts',
                    subtitle: 'New and revised university notices',
                    trailing: SettingsSwitch(valueListenable: inbox.alerts, onChanged: (on) async {
                      if (!await inbox.settings(enable: on) && context.mounted) {
                        showMessage(context, 'Unable to change alerts.', error: true);
                      }
                    })),
                  if (inbox.alerts.value && !inbox.allowed)
                    TextButton(onPressed: () => inbox.settings(open: true),
                      child: const Text('Allow notifications in Android settings')),
                  TextField(controller: search, onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
                      hintText: 'Search notices or semester')),
                  Text(inbox.failed ? 'Offline · Showing saved notices'
                    : checked == null ? 'Saved BEU notices' :
                    'Feed checked ${local.formatShortDate(checked)} · ${TimeOfDay.fromDateTime(checked).format(context)}',
                    style: Theme.of(context).textTheme.bodySmall),
                ])),
              SingleChildScrollView(scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(spacing: 8, children: [
                  for (final name in ['All', 'Exams', 'Results', 'Registration', 'Scholarships', 'Academic', 'Tenders'])
                    ChoiceChip(label: Text(name), selected: name == category,
                      onSelected: (_) => setState(() => category = name)),
                ])),
              const SizedBox(height: 8),
            ]);
            if (rows.isEmpty) return const Center(child: Text('No matching notices'));
            final n = rows[index - 1];
            final fresh = inbox.isNew(n);
            return ListTile(
              leading: Icon(n.pdf ? Icons.picture_as_pdf_outlined : Icons.open_in_new,
                color: fresh ? colors.primary : colors.onSurfaceVariant),
              title: Text(n.title, style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontWeight: fresh ? FontWeight.w700 : FontWeight.w500)),
              subtitle: Text('${fresh ? "Unread · " : ""}${n.revised ? "Revised · " : ""}${n.category} · ${n.date}'),
              onTap: () => _open(n),
            );
          }));
    })),
  );
}
