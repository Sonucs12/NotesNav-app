import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/web_resource_search.dart';
import 'index_admin_cache.dart';
import '../notices/beu_notices.dart';
import '../../ui/widgets/app_action_row.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/page_body.dart';
import '../../ui/widgets/section_card.dart';

class IndexAdminService {
  static final _endpoint = Uri.parse('https://notesnav.vercel.app/api/admin/search-index');

  static Future<Map<String, dynamic>?> request(User user, {bool access = false}) async {
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return null;
    final token = await user.getIdToken();
    if (token == null) return null;
    final uri = access ? _endpoint.replace(queryParameters: {'access': '1'}) : _endpoint;
    final response = await http.get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return null;
    if (response.statusCode == 401 || response.statusCode == 403) {
      await IndexAdminCache.rememberAccess(user.uid, false);
      return null;
    }
    if (response.statusCode != 200) throw StateError('Report unavailable');
    final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    if (access && data['admin'] != true || !access && data['version'] != 1) {
      throw StateError('Invalid report');
    }
    await IndexAdminCache.rememberAccess(user.uid, true);
    if (!access) await IndexAdminCache.rememberReport(user.uid, data);
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      await IndexAdminCache.clear(user.uid);
      return null;
    }
    return data;
  }

  static Future<bool> hasAccess(User user) async {
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return false;
    final cached = await IndexAdminCache.access(user.uid);
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return false;
    if (cached != null) return cached;
    return (await request(user, access: true))?['admin'] == true;
  }

  static Future<Map<String, int>> deviceCooldowns() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('public_education_host_cooldown_v1');
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map;
      final now = DateTime.now().millisecondsSinceEpoch;
      return {for (final e in decoded.entries)
        if (e.key is String && e.value is int && (e.value as int) > now)
          (e.key as String): e.value as int};
    } catch (_) { return {}; }
  }
}

class IndexAdminShortcut extends StatefulWidget {
  const IndexAdminShortcut({super.key, required this.user});
  final User user;

  @override
  State<IndexAdminShortcut> createState() => _IndexAdminShortcutState();
}

class _IndexAdminShortcutState extends State<IndexAdminShortcut> {
  late final Future<bool> _allowed = _check();

  Future<bool> _check() async {
    try {
      return await IndexAdminService.hasAccess(widget.user);
    } catch (_) { return false; }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _allowed,
    builder: (_, snapshot) => snapshot.data != true ? const SizedBox.shrink() :
      SectionCard(icon: Icons.admin_panel_settings_outlined, title: 'Administration',
        children: [SectionCardRows(children: [
          AppActionRow(icon: Icons.notifications_active_outlined, title: 'Notice crawler',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const _NoticeReport()))),
          AppActionRow(icon: Icons.analytics_outlined, title: 'Search index monitor',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => IndexAdminScreen(user: widget.user)))),
        ])]),
  );
}

class _NoticeReport extends StatelessWidget {
  const _NoticeReport();

  @override
  Widget build(BuildContext context) {
    final inbox = BeuInbox.instance;
    final local = MaterialLocalizations.of(context);
    String date(DateTime? at) {
      if (at == null) return 'Unknown';
      final time = at.toLocal();
      return '${local.formatShortDate(time)} · ${TimeOfDay.fromDateTime(time).format(context)}';
    }

    return Scaffold(appBar: AppBar(title: const Text('Notice crawler')),
      body: ListenableBuilder(listenable: inbox, builder: (context, _) {
        final theme = Theme.of(context);
        final healthy = inbox.health.values.where((s) => s['ok'] == true).length;
        return PageBody(title: 'Notice crawler', showTitle: false, children: [
          SectionCard(icon: Icons.monitor_heart_outlined, title: 'Crawl status', children: [
            Text(inbox.checked == null ? 'Bundled snapshot' : 'Feed checked ${date(inbox.checked)}'),
            if (inbox.failed) const Text('Feed unavailable. Showing saved data.'),
            _MetricRow(label: 'Healthy at last report', value: '$healthy / ${noticeSources.length}'),
            _MetricRow(label: 'Stored notices', value: '${inbox.items.length} / ${noticeSources.length * 5}'),
            Text('Snapshots update when notices or source status change. Times below are reported checks.',
              style: theme.textTheme.bodySmall),
          ]),
          SectionCard(icon: Icons.schedule, title: 'Schedule and usage', children: [
            const _MetricRow(label: 'Window (IST)', value: '08:00–23:00'),
            const _MetricRow(label: 'Scheduled runs / day', value: '180'),
            const _MetricRow(label: 'BEU', value: 'Every 5 min'),
            const _MetricRow(label: 'Other sources', value: 'Hourly'),
            const _MetricRow(label: 'Per source', value: '5 notices'),
            const _MetricRow(label: 'Run timeout', value: '5 min'),
            const _MetricRow(label: 'Firestore reads / writes', value: '0 / 0'),
            Text('675 planned source requests per day before retries. Manual runs, delays and failures can change this total. '
              'GitHub billing and remaining quotas are not queried.', style: theme.textTheme.bodySmall),
          ]),
          SectionCard(icon: Icons.public, title: 'Source reports', children: [
            SectionCardRows(dividers: true, children: [
              for (final source in noticeSources.entries)
                Builder(builder: (context) {
                  final report = inbox.health[source.key] as Map?;
                  final count = inbox.items.where((n) => n.source == source.key).length;
                  final ok = report?['ok'] == true;
                  final checked = date(DateTime.tryParse(report?['checked'] as String? ?? ''));
                  final last = date(DateTime.tryParse(report?['lastSuccess'] as String? ?? ''));
                  return ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(ok ? Icons.check_circle_outline : Icons.info_outline,
                      color: ok ? theme.colorScheme.primary : theme.colorScheme.error),
                    title: Text(source.value), trailing: Text('$count / 5'),
                    subtitle: Text(report == null ? 'Waiting for report' :
                      '${ok ? "OK" : "Degraded"} · ${report["requests"]} requests\\n$checked'
                      '${ok ? "" : "\\nLast success $last"}'));
                }),
            ]),
          ]),
        ]);
      }));
  }
}

class IndexAdminScreen extends StatefulWidget {
  const IndexAdminScreen({super.key, required this.user});
  final User user;
  @override
  State<IndexAdminScreen> createState() => _IndexAdminScreenState();
}

class _IndexAdminScreenState extends State<IndexAdminScreen> {
  Map<String, dynamic>? _report;
  int _activeCooldowns = 0;
  final _device = ValueNotifier<_DeviceSnapshot>(const _DeviceSnapshot({}, []));
  final _loading = ValueNotifier<bool>(true);
  bool _denied = false, _error = false;
  StreamSubscription<User?>? _auth;
  bool get _sameUser => FirebaseAuth.instance.currentUser?.uid == widget.user.uid;

  @override
  void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid != widget.user.uid && mounted) {
        _device.value = const _DeviceSnapshot({}, []);
        setState(() { _report = null; _denied = true; });
        _loading.value = false;
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _auth?.cancel();
    _loading.dispose();
    _device.dispose();
    super.dispose();
  }

  void _applyReport(Map<String, dynamic>? report) {
    final denied = report == null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final active = _rows(report?['hosts']).where((row) =>
      (row['blockedUntil'] as num? ?? 0) * 1000 > now).length;
    if (_sameJson(_report, report) && _activeCooldowns == active && _denied == denied && !_error) return;
    setState(() {
      _report = report;
      _activeCooldowns = active;
      _denied = denied;
      _error = false;
    });
  }

  Future<void> _load({bool force = false}) async {
    if (!mounted || !_sameUser) return;
    try {
      final cached = await IndexAdminCache.report(widget.user.uid);
      if (!mounted || !_sameUser) return;
      if (_report == null && cached != null) _applyReport(cached.report);
      final local = await Future.wait<Object>([
        IndexAdminService.deviceCooldowns(),
        WebResourceService.instance.cachedLiveResources(),
      ]);
      if (!mounted || !_sameUser) return;
      final next = _DeviceSnapshot(local[0] as Map<String, int>, local[1] as List<WebResource>);
      if (!_device.value.sameAs(next)) _device.value = next;
      if (!force && cached?.fresh == true) return;
      final report = await IndexAdminService.request(widget.user);
      if (!mounted || !_sameUser) return;
      if (report == null) _device.value = const _DeviceSnapshot({}, []);
      _applyReport(report);
    } catch (_) {
      if (!mounted || !_sameUser) return;
      if (_report != null) {
        showMessage(context, 'Could not refresh report. Showing saved data.', error: true);
      } else {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _sameUser) _loading.value = false;
    }
  }

  void _refresh() {
    if (_loading.value || !_sameUser) return;
    _loading.value = true;
    unawaited(_load(force: true));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Search index monitor'), actions: [
      ValueListenableBuilder<bool>(
        valueListenable: _loading,
        builder: (context, loading, _) => IconButton(
          onPressed: loading ? null : _refresh,
          icon: loading
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh),
          tooltip: 'Refresh report',
        ),
      ),
    ]),
    body: !_sameUser || _denied ? const Center(child: Text('Admin access required.')) :
      _report != null ? _ReportBody(report: _report!, device: _device) :
      ValueListenableBuilder<bool>(
        valueListenable: _loading,
        builder: (context, loading, _) => loading
          ? const Center(child: CircularProgressIndicator())
          : Center(child: TextButton(onPressed: _refresh,
              child: Text(_error ? 'Report unavailable. Retry' : 'Refresh report'))),
      ),
  );
}

bool _sameJson(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    return a.length == b.length && a.keys.every(
      (key) => b.containsKey(key) && _sameJson(a[key], b[key]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

class _DeviceSnapshot {
  const _DeviceSnapshot(this.cooldowns, this.local);
  final Map<String, int> cooldowns;
  final List<WebResource> local;

  bool sameAs(_DeviceSnapshot other) {
    if (!mapEquals(cooldowns, other.cooldowns) || local.length != other.local.length) return false;
    for (var i = 0; i < local.length; i++) {
      if (!local[i].sameMetadata(other.local[i])) return false;
    }
    return true;
  }
}

String _date(Object? raw, {bool millis = false}) {
  final n = raw is num ? raw.toInt() : 0;
  if (n <= 0) return 'Not recorded';
  final d = DateTime.fromMillisecondsSinceEpoch(millis ? n : n * 1000).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

List<Map<String,dynamic>> _rows(Object? value) => value is List
    ? value.whereType<Map>().map((m) => Map<String,dynamic>.from(m)).toList()
    : const [];

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.report, required this.device});
  final Map<String,dynamic> report;
  final ValueListenable<_DeviceSnapshot> device;

  @override
  Widget build(BuildContext context) {
    final latest = Map<String,dynamic>.from(report['latest'] as Map? ?? {});
    final formats = Map<String,dynamic>.from(report['formats'] as Map? ?? {});
    final hosts = _rows(report['hosts']);
    final blocked = hosts.where((row) => row['blockedUntil'] is num &&
      (row['blockedUntil'] as num) * 1000 > DateTime.now().millisecondsSinceEpoch).toList();
    final failed = hosts.where((row) => (row['failures'] as num? ?? 0) > 0).toList();
    final recent = _rows(report['recent']);
    final history = _rows(report['history']);
    final browser = _rows(report['browser']);
    return PageBody(title: 'Index overview', showTitle: false, children: [
      SectionCard(icon: Icons.analytics_outlined, title: 'Index overview', children: [
        Text('Last report: ${_date(latest['at'])} · ${latest['kind'] ?? ''}',
          style: Theme.of(context).textTheme.bodySmall),
        _StatValue(label: 'Total indexed', value: '${latest['total'] ?? 0}', prominent: true),
        _FormatBreakdown(formats: formats),
        _StatGroup(onTap: (index) {
          const keys = ['added', 'updated', 'removed'];
          const labels = ['New', 'Updated', 'Removed'];
          final key = keys[index];
          final changes = report['changes'];
          final count = latest[key] as int? ?? 0;
          final rows = changes is Map ? _rows(changes[key]) : <Map<String,dynamic>>[];
          if (changes is! Map && key == 'added') {
            rows.addAll(recent.where((item) => item['indexedAt'] == latest['at']).take(count));
          }
          final title = '${labels[index]} resources ($count)';
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ReviewList(
            title: title, rows: rows,
            notice: rows.length < count
              ? rows.isEmpty ? 'This report only saved the count. Refresh after the next crawl.'
                : 'Showing ${rows.length} of $count changes saved in this report.'
              : null,
            row: (context, row) => _resourceRow(context, {...row,
              'indexedAt': latest['at'], 'change': key}),
          )));
        }, items: [
          ('New', '${latest['added'] ?? 0}'),
          ('Updated', '${latest['updated'] ?? 0}'),
          ('Removed', '${latest['removed'] ?? 0}'),
        ]),
      ]),
      SectionCard(icon: Icons.shield_outlined, title: 'Source status', children: [
        _StatGroup(items: [
          ('Hosts', '${hosts.length}'),
          ('Cooldowns', '${blocked.length}'),
          ('Failures', '${failed.length}'),
        ]),
        Text('403 = access refused; 429 = rate limited. A failed source is not necessarily blocked.',
          style: Theme.of(context).textTheme.bodySmall),
        SectionCardRows(children: [
          AppActionRow(icon: Icons.block, title: 'Crawler cooldowns (${blocked.length})',
            onTap: () => _openList(context, 'Crawler cooldowns', blocked, _hostRow)),
          AppActionRow(icon: Icons.language, title: 'All source hosts (${hosts.length})',
            onTap: () => _openList(context, 'Source hosts', hosts, _hostRow)),
        ]),
        for (final row in browser)
          _MetricRow(label: 'Browser crawler · ${row['status']}', value: _date(row['lastAttempt'])),
      ]),
      ValueListenableBuilder<_DeviceSnapshot>(
        valueListenable: device,
        builder: (context, snapshot, _) => _DevicePanel(snapshot: snapshot),
      ),
      SectionCard(icon: Icons.fact_check_outlined, title: 'Review index', children: [
        SectionCardRows(children: [
          AppActionRow(icon: Icons.fiber_new_outlined, title: 'Recent additions (${recent.length})',
            onTap: () => _openList(context, 'Recent additions', recent, _resourceRow)),
          AppActionRow(icon: Icons.history, title: 'Crawl history (${history.length})',
            onTap: () => _openList(context, 'Crawl history', history, _historyRow)),
        ]),
        Text('Recent additions retains up to 500 links; history retains 30 runs. Review opens the original resource.',
          style: Theme.of(context).textTheme.bodySmall),
      ]),
    ]);
  }

  static void _openList(BuildContext context, String title, List<Map<String,dynamic>> rows,
      Widget Function(BuildContext, Map<String,dynamic>) row, {bool grouped = false}) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ReviewList(title: title, rows: rows, row: row, grouped: grouped)));
  }

  static Widget _hostRow(BuildContext context, Map<String,dynamic> row) {
    final active = (row['blockedUntil'] as num? ?? 0) * 1000 > DateTime.now().millisecondsSinceEpoch;
    final state = active ? (row['status'] == 429 ? '429 · Rate limited' : '403 · Access refused') :
      (row['failures'] as num? ?? 0) > 0 ? 'Source failure recorded' : 'No active block recorded';
    return ListTile(
      title: Text('${row['host']}', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('$state\n${row['total']} indexed · +${row['added']} latest run\n'
        'Last checked: ${_date(row['checked'])}'
        '${active ? '\nCooldown until: ${_date(row['blockedUntil'])}' : ''}'),
      leading: Icon(active ? Icons.block : Icons.language),
    );
  }

  static Widget _resourceRow(BuildContext context, Map<String,dynamic> row) {
    return ListTile(
      leading: Icon(row['format'] == 'pdf' ? Icons.picture_as_pdf_outlined :
        row['format'] == 'image' ? Icons.image_outlined : Icons.language,
        color: Theme.of(context).colorScheme.primary),
      title: Text('${row['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${row['publisher']} · ${'${row['format']}'.toUpperCase()}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(_date(row['indexedAt']), style: Theme.of(context).textTheme.bodySmall),
            if (row['change'] == 'removed')
              const Text('Removed from index · last known link'),
            if (row['change'] != null)
              Text('${row['url']}', maxLines: 2, overflow: TextOverflow.ellipsis),
            if (row['diff'] is Map)
              for (final entry in (row['diff'] as Map).entries)
                if (entry.value is List && entry.value.length == 2)
                  Text('${entry.key} · ${entry.value[0] ?? "—"} → ${entry.value[1] ?? "—"}',
                    style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      trailing: const Icon(Icons.open_in_new, size: 20),
      onTap: () async {
        final url = '${row['url']}';
        try {
          if (!WebResource.validUrl(url) || !await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
            throw StateError('Could not open');
          }
        } catch (_) {
          if (context.mounted) showMessage(context, 'Could not open resource.', error: true);
        }
      },
    );
  }

  static Widget _historyRow(BuildContext context, Map<String,dynamic> row) => ListTile(
    leading: const Icon(Icons.history),
    title: Text('${_date(row['at'])} · ${row['kind']}'),
    subtitle: Text('+${row['added']} new · ${row['updated']} updated · ${row['removed']} removed'),
    trailing: Text('${row['total']}'),
  );
}

class _DevicePanel extends StatelessWidget {
  const _DevicePanel({required this.snapshot});
  final _DeviceSnapshot snapshot;

  @override
  Widget build(BuildContext context) => SectionCard(
    icon: Icons.phone_android, title: 'This device', children: [
      _StatGroup(items: [
        ('Cached resources', '${snapshot.local.length}'),
        ('Local cooldowns', '${snapshot.cooldowns.length}'),
      ]),
      if (snapshot.cooldowns.isEmpty) const Text('No active local cooldowns.')
      else for (final entry in snapshot.cooldowns.entries)
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry.key, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall),
          Text('Until ${_date(entry.value, millis: true)}',
            style: Theme.of(context).textTheme.bodySmall),
        ]),
      SectionCardRows(children: [
        AppActionRow(icon: Icons.folder_open_outlined, title: 'Review local discoveries',
          onTap: () => _ReportBody._openList(context, 'Local discoveries', [
            for (final row in snapshot.local) {
              'title': row.title, 'url': row.url, 'publisher': row.publisher, 'format': row.format,
              'indexedAt': (DateTime.tryParse(row.checkedAt ?? '')?.millisecondsSinceEpoch ?? 0) ~/ 1000,
            },
          ], _ReportBody._resourceRow, grouped: true)),
      ]),
      Text('Device discoveries and cooldowns are separate from the scheduled crawler.',
        style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _StatValue extends StatelessWidget {
  const _StatValue({required this.label, required this.value, this.prominent = false});
  final String label, value;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: theme.textTheme.bodySmall),
      const SizedBox(height: 4),
      Text(value, style: (prominent ? theme.textTheme.headlineLarge : theme.textTheme.titleLarge)
        ?.copyWith(fontWeight: FontWeight.w700, color: prominent ? theme.colorScheme.primary : null)),
    ]);
  }
}

class _StatGroup extends StatelessWidget {
  const _StatGroup({required this.items, this.onTap});
  final ValueChanged<int>? onTap;
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      for (var i = 0; i < items.length; i++)
        Expanded(child: onTap == null
          ? _StatValue(label: items[i].$1, value: items[i].$2)
          : InkWell(onTap: () => onTap!(i), borderRadius: BorderRadius.circular(8),
              child: Row(children: [
                Expanded(child: _StatValue(label: items[i].$1, value: items[i].$2)),
                const Icon(Icons.chevron_right, size: 16),
              ]))),
    ],
  );
}

class _FormatBreakdown extends StatelessWidget {
  const _FormatBreakdown({required this.formats});
  final Map<String, dynamic> formats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    int count(String key) => ((formats[key] as num?)?.toInt() ?? 0).clamp(0, 1 << 31).toInt();
    final values = [
      ('PDFs', count('pdf'), colors.primary),
      ('Pages', count('page'), colors.secondary),
      ('Images', count('image'), colors.tertiary),
    ];
    final total = values.fold<int>(0, (sum, item) => sum + item.$2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Resource formats', style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      Semantics(label: values.map((v) => '${v.$1}: ${v.$2}').join(', '),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(height: 8, child: total == 0
            ? ColoredBox(color: colors.outlineVariant)
            : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final item in values)
                  if (item.$2 > 0) Expanded(flex: item.$2, child: ColoredBox(color: item.$3)),
              ])),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 14, runSpacing: 6, children: [
        for (final item in values)
          Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
            Icon(Icons.circle, size: 9, color: item.$3),
            Text('${item.$1} ${item.$2}', style: theme.textTheme.bodySmall),
          ]),
      ]),
    ]);
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
    Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
    Flexible(child: Text(value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.titleSmall)),
  ]);
}

class _ReviewList extends StatefulWidget {
  const _ReviewList({required this.title, required this.rows, required this.row, this.grouped = false, this.notice});
  final String? notice;
  final bool grouped;
  final String title;
  final List<Map<String,dynamic>> rows;
  final Widget Function(BuildContext, Map<String,dynamic>) row;

  @override
  State<_ReviewList> createState() => _ReviewListState();
}

class _ReviewListState extends State<_ReviewList> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  String _format = 'all';
  late final _searchText = [
    for (final row in widget.rows)
      '${row['title'] ?? ''} ${row['publisher'] ?? ''} ${row['host'] ?? ''} ${row['format'] ?? ''} ${row['url'] ?? ''} ${row['diff'] ?? ''}'.toLowerCase(),
  ];
  late List<int> _visible = List<int>.generate(widget.rows.length, (i) => i);
  bool get _resources => widget.rows.isNotEmpty && widget.rows.first.containsKey('format');
  bool get _searchable => _resources || (widget.rows.isNotEmpty && widget.rows.first.containsKey('host'));

  void _filter({String? format}) {
    final selected = format ?? _format;
    final query = _query.text.trim().toLowerCase();
    final next = <int>[
      for (var i = 0; i < widget.rows.length; i++)
        if ((selected == 'all' || widget.rows[i]['format'] == selected) &&
          (query.isEmpty || _searchText[i].contains(query))) i,
    ];
    final changed = !listEquals(next, _visible);
    if (!changed && selected == _format) return;
    setState(() {
      _format = selected;
      if (changed) _visible = next;
    });
    if (changed && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: widget.rows.isEmpty ? Center(child: Padding(padding: const EdgeInsets.all(20),
        child: Text(widget.notice ?? 'Nothing recorded.', textAlign: TextAlign.center))) :
        Column(children: [
          if (widget.notice != null) Padding(padding: const EdgeInsets.all(12), child: Text(widget.notice!)),
          if (_searchable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _query,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search records'),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 180), () => _filter());
                },
              ),
            ),
          if (_resources)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 6, children: [
                for (final entry in const [('all', 'All'), ('pdf', 'PDFs'), ('page', 'Pages'), ('image', 'Images')])
                  ChoiceChip(label: Text(entry.$2), selected: _format == entry.$1,
                    onSelected: (_) {
                      if (_format == entry.$1) return;
                      _debounce?.cancel();
                      _filter(format: entry.$1);
                    }),
              ])),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Align(alignment: Alignment.centerLeft,
              child: Text('${_visible.length} of ${widget.rows.length} records', style: theme.textTheme.bodySmall)),
          ),
          Expanded(child: _visible.isEmpty
            ? const Center(child: Text('No matching records.'))
            : widget.grouped
              ? Card(
                  margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  clipBehavior: Clip.antiAlias,
                  child: _buildList(),
                )
              : _buildList()),
        ]),
    );
  }

  Widget _buildList() => ListView.separated(
    controller: _scroll,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: widget.grouped
      ? const EdgeInsets.symmetric(vertical: 4)
      : const EdgeInsets.fromLTRB(12, 4, 12, 16),
    itemCount: _visible.length,
    separatorBuilder: (context, index) => SizedBox(height: widget.grouped ? 2 : 6),
    itemBuilder: (context, i) {
      final index = _visible[i];
      final child = Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: widget.row(context, widget.rows[index]),
      );
      if (widget.grouped) return KeyedSubtree(key: ValueKey(index), child: child);
      return Card(
        key: ValueKey(index),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    },
  );

}
