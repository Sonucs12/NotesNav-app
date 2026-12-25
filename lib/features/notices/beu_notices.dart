import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../ui/widgets/app_segmented_tabs.dart';
import '../../ui/widgets/app_swipe_tab_pager.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/list_row_style.dart';
import '../../ui/widgets/section_card.dart';
import '../../ui/widgets/settings_detail_row.dart';
import '../../services/study_reminders.dart';

const _asset = 'assets/beu/notices.json';
const _feed = 'https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/$_asset';
const _channel = MethodChannel('notesnav/beu');

const noticeSources = {
  'beu': 'BEU', 'sbte': 'SBTE', 'gate': 'GATE', 'isro': 'ISRO',
  'bhel': 'BHEL', 'drdo': 'DRDO', 'barc': 'BARC', 'scholarships': 'Scholarships',
};

const _inboxFilters = {'all': 'All', ...noticeSources};

const _hosts = {
  'beu': {'beu-bih.ac.in', 'www.beu-bih.ac.in', 'results.beup.ac.in'},
  'sbte': {'sbte.bihar.gov.in', 'sbteonline.bihar.gov.in'},
  'gate': {'gate2027.iitm.ac.in'},
  'isro': {'www.isro.gov.in'},
  'bhel': {'careers.bhel.in', 'careers1.bhel.in', 'bpl.bhel.com'},
  'drdo': {'rac.gov.in'},
  'barc': {'www.barc.gov.in'},
  'scholarships': {'scholarships.gov.in'},
};

class BeuNotice {
  BeuNotice(Map<String, dynamic> data, {this.source = 'beu'})
      : kind = data['kind'] as String? ?? 'Published',
        deadline = DateTime.tryParse(data['deadline'] as String? ?? ''),
        title = data['title'] as String, date = data['date'] as String,
        id = data['id'] as String, revision = data['revision'] as String,
        revised = data['revised'] == true, version = data['version'] as int,
        uri = Uri.parse(data['url'] as String) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty ||
        uri.hasPort || _hosts[source]?.contains(uri.host) != true ||
        title.trim().isEmpty || id.isEmpty || revision.isEmpty) {
      throw const FormatException('Invalid official notice');
    }
  }
  final String title, date, id, revision, source, kind;
  final DateTime? deadline;
  String get label => noticeSources[source]!;
  late final DateTime published = DateTime.parse(date);
  final Uri uri;
  final bool revised;
  final int version;
  String get key => '$id:$revision';
  bool get pdf => uri.path.toLowerCase().endsWith('.pdf');
  late final String category = switch (source) {
    'scholarships' => 'Scholarships',
    'gate' => 'Exams',
    'isro' || 'bhel' || 'drdo' || 'barc' => 'Recruitment',
    _ => _category(title.toLowerCase()),
  };

  static String _category(String text) {
    if (text.contains('tender')) return 'Tenders';
    if (text.contains('scholarship')) return 'Scholarships';
    if (text.contains('result')) return 'Results';
    if (RegExp(r'registration|admission|form fill').hasMatch(text)) return 'Registration';
    if (RegExp(r'exam|admit card|practical').hasMatch(text)) return 'Exams';
    return 'Academic';
  }
}

typedef NoticeSnapshot = ({List<BeuNotice> items, Map<String, dynamic> health});

NoticeSnapshot parseSnapshot(String raw) {
  final root = jsonDecode(raw) as Map<String, dynamic>;
  final feeds = root['sources'] as Map? ?? const {};
  final excluded = RegExp(r'\b(?:a\.?k\.?u|aryabhatta? knowledge university)\b', caseSensitive: false);
  final result = <BeuNotice>[];
  for (final source in noticeSources.keys) {
    final group = source == 'beu' ? root : feeds[source];
    if (group == null) continue;
    final seen = <String>{};
    final rows = <BeuNotice>[];
    for (final rawRow in group['items'] as List) {
      final row = rawRow as Map<String, dynamic>;
      if (excluded.hasMatch(row['title'] as String)) continue;
      final host = Uri.tryParse(row['url'] as String)?.host;
      if (!_hosts[source]!.contains(host)) continue;
      final item = BeuNotice(row, source: source);
      if (DateTime.tryParse(item.date) == null) continue;
      if (seen.add(source == 'beu' ? item.uri.toString() : item.id)) rows.add(item);
    }
    rows.sort((a, b) => b.published.compareTo(a.published));
    result.addAll(rows.take(5));
  }
  if (result.isEmpty) throw const FormatException('Empty notice feed');
  result.sort((a, b) => b.published.compareTo(a.published));
  return (items: result, health: Map<String, dynamic>.from(root['health'] as Map? ?? const {}));
}

List<BeuNotice> parseNotices(String raw) => parseSnapshot(raw).items;

int latestVersion(Iterable<BeuNotice> items) => items.fold<int>(0,
  (version, n) => version > n.version ? version : n.version);

class BeuInbox extends ChangeNotifier with WidgetsBindingObserver {
  BeuInbox._();
  static final instance = BeuInbox._();
  final unread = ValueNotifier(0);
  final alerts = {for (final source in noticeSources.keys) source: ValueNotifier(false), 'resources': ValueNotifier(false)};
  Map<String, dynamic> health = {};
  int versionFor(String source) => latestVersion(items.where((n) => n.source == source));

  void _apply(NoticeSnapshot next) {
    items = next.items;
    health = next.health;
  }
  Set<String> _seen = {};
  List<BeuNotice> items = [];
  DateTime? checked;
  bool loading = false, failed = false;
  final allowed = ValueNotifier(true);
  Future<void>? _setup;
  Future<void>? _fetch;
  bool get android => PlatformCapabilities.current.nativeNotifications;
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
      final cached = prefs.getString('beu.feed');
      try {
        final data = await compute(parseSnapshot, cached ?? seed);
        if (data.health.isEmpty) throw const FormatException('Legacy cache');
        _apply(data);
      } catch (_) {
        _apply(await compute(parseSnapshot, seed));
        checked = null;
        await prefs.remove('beu.etag');
      }
      if (!prefs.containsKey('beu.read') || !prefs.containsKey('notices.multi')) {
        final first = !prefs.containsKey('beu.read');
        _seen.addAll(items.where((n) => first || n.source != 'beu').map((n) => n.key));
        await prefs.setStringList('beu.read', _seen.toList());
        await prefs.setBool('notices.multi', true);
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
    _seen.retainAll(items.map((n) => n.key));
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
    if (android) {
      final targets = notice == null ? noticeSources.keys : [notice.source];
      for (final source in targets) {
        final version = versionFor(source);
        if (alerts[source]!.value && version > 0 &&
            !items.any((n) => n.source == source && n.version == version && isNew(n))) {
          unawaited(settings(source: source, acknowledge: true));
        }
      }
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
        final next = await compute(parseSnapshot, raw);
        if (next.health.isEmpty) throw const FormatException('Legacy response');
        if (noticeSources.keys.any((key) =>
            versionFor(key) > 0 && !next.items.any((n) => n.source == key))) {
          throw const FormatException('Incomplete feed');
        }
        _apply(next);
        await prefs.setString('beu.feed', raw);
        if (response.headers['etag'] != null) {
          await prefs.setString('beu.etag', response.headers['etag']!);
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

  Future<bool> settings({String source = 'beu', bool? enable, bool open = false, bool acknowledge = false}) async {
    if (!android) return false;
    try {
      final data = await _channel.invokeMapMethod<String, bool>(
        acknowledge ? 'read' : open ? 'settings' : enable == null ? 'status' : 'set',
        {'source': source, 'enabled': enable, 'version': versionFor(source)});
      for (final key in alerts.keys) {
        alerts[key]!.value = data?[key] == true;
      }
      allowed.value = data?['allowed'] == true;
      return true;
    } catch (_) {
      return false;
    }
  }
}

class BeuNotificationSettings extends StatelessWidget {
  const BeuNotificationSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = BeuInbox.instance;
    return SectionCard(icon: Icons.notifications_outlined, title: 'Notifications', children: [
      if (inbox.android) StudyReminders.settingsRow(),
      for (final entry in noticeSources.entries)
        SettingsDetailRow(title: '${entry.value} alerts',
          trailing: SettingsSwitch(valueListenable: inbox.alerts[entry.key]!, onChanged: (on) async {
            await inbox.start();
            if (!await inbox.settings(source: entry.key, enable: on) && context.mounted) {
              showMessage(context, 'Unable to change alerts.', error: true);
            }
          })),
      if (inbox.android)
        SettingsDetailRow(title: 'New study resources',
          trailing: SettingsSwitch(valueListenable: inbox.alerts['resources']!, onChanged: (on) async {
            await inbox.start();
            if (!await inbox.settings(source: 'resources', enable: on) && context.mounted) {
              showMessage(context, 'Unable to change alerts.', error: true);
            }
          })),
      ListenableBuilder(listenable: Listenable.merge([...inbox.alerts.values, inbox.allowed]),
        builder: (context, _) => !inbox.allowed.value && inbox.alerts.values.any((v) => v.value)
          ? TextButton(onPressed: () => inbox.settings(open: true),
              child: const Text('Allow notifications in Android settings'))
          : const SizedBox.shrink()),
    ]);
  }
}

class BeuBell extends StatelessWidget {
  const BeuBell({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: BeuInbox.instance.unread, builder: (_, count, __) => IconButton(
      tooltip: 'Official notices', onPressed: onTap,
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
  String source = 'all';
  bool searching = false;
  String category = 'All';
  String query = '';
  final search = TextEditingController();
  final _pages = PageController();
  final _sourceKeys = _inboxFilters.keys.toList();

  @override
  void dispose() {
    _pages.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() => inbox.start();

  Future<void> _open(BeuNotice item) async {
    if (item.pdf) {
      widget.openPdf(PdfNote(id: 'beu-${item.key.replaceAll(':', '-')}',
        title: item.title, filePath: item.uri.toString(), subjectId: 'external-web',
        subjectName: 'Official notices', semesterId: 'external', semesterName: item.label));
    } else {
      try {
        if (!await launchUrl(item.uri, mode: LaunchMode.externalApplication)) throw Exception();
      } catch (_) {
        if (mounted) showMessage(context, 'Could not open the official link.', error: true);
        return;
      }
    }
    await inbox.read(item);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Official notices'), actions: [
      IconButton(tooltip: searching ? 'Close search' : 'Search notices',
        icon: Icon(searching ? Icons.close : Icons.search), onPressed: () => setState(() {
          searching = !searching;
          search.clear();
          query = '';
          category = 'All';
        })),
      IconButton(tooltip: 'Mark all as read', icon: const Icon(Icons.done_all_rounded),
        onPressed: () => inbox.read()),
    ]),
    body: SafeArea(top: false, child: ListenableBuilder(listenable: inbox, builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final checked = inbox.checked?.toLocal();
      final local = MaterialLocalizations.of(context);
      final categories = {'All', ...inbox.items.map((n) => n.category), category};
      Widget page(String key) {
        final rows = inbox.items.where((n) => (key == 'all' || n.source == key) &&
          (category == 'All' || category == n.category) &&
          '${n.label} ${n.title}'.toLowerCase().contains(query)).toList();
        return RefreshIndicator(onRefresh: () => inbox.refresh(force: true),
          child: ListView(key: PageStorageKey('notices-$key'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                child: Text(inbox.failed ? 'Offline · Showing saved notices'
                  : checked == null ? 'Latest notices' :
                  'Checked ${local.formatShortDate(checked)} · ${TimeOfDay.fromDateTime(checked).format(context)}',
                  style: Theme.of(context).textTheme.bodySmall)),
              if (rows.isEmpty && !inbox.loading)
                Center(child: Text(inbox.failed && inbox.items.isEmpty
                  ? 'No saved notices. Pull down to retry.' : 'No matching notices')),
              if (rows.isNotEmpty) Card(clipBehavior: Clip.antiAlias,
                child: SectionCardRows(dividers: true, children: [
                  for (final n in rows)
                    ListTile(key: ValueKey(n.key), horizontalTitleGap: 10,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      leading: Badge(isLabelVisible: inbox.isNew(n),
                        child: Icon(n.pdf ? Icons.picture_as_pdf_outlined : Icons.open_in_new,
                          color: inbox.isNew(n) ? colors.primary : colors.onSurfaceVariant)),
                      title: Text(n.title, style: pdfListTitleStyle(context)),
                      subtitle: Text('${n.label} · ${n.kind} ${local.formatShortDate(n.published)}'
                        '${n.deadline == null ? "" : " · Deadline ${local.formatShortDate(n.deadline!)}"}'
                        '${n.revised ? " · Revised" : ""}${inbox.isNew(n) ? " · Unread" : ""}',
                        style: Theme.of(context).textTheme.bodySmall),
                      onTap: () => _open(n)),
                ])),
            ]));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
            AppSegmentedTabs<String>(
              selected: source, revealSelected: true,
              onChanged: (value) => animateAppTabPage(context, _pages, _sourceKeys.indexOf(value)),
              items: [for (final entry in _inboxFilters.entries)
                AppTabItem(value: entry.key, label: entry.value)]),
            if (searching) ...[
              TextField(controller: search, autofocus: true,
                onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
                  hintText: 'Search notices or semester')),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 8, children: [
                for (final name in categories)
                  ChoiceChip(label: Text(name), selected: name == category,
                    onSelected: (_) => setState(() => category = name)),
              ])),
            ],
          ])),
        Expanded(child: AppSwipeTabPager(
          controller: _pages, itemCount: _sourceKeys.length,
          onPageChanged: (index) => setState(() { source = _sourceKeys[index]; category = 'All'; }),
          itemBuilder: (context, index) => page(_sourceKeys[index]))),
      ]);
    })),
  );
}
