import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/web_resource_search.dart';
import 'index_admin_cache.dart';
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
          AppActionRow(icon: Icons.analytics_outlined, title: 'Search index monitor',
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => IndexAdminScreen(user: widget.user)))),
        ])]),
  );
}

class IndexAdminScreen extends StatefulWidget {
  const IndexAdminScreen({super.key, required this.user});
  final User user;
  @override
  State<IndexAdminScreen> createState() => _IndexAdminScreenState();
}

class _IndexAdminScreenState extends State<IndexAdminScreen> {
  Map<String, dynamic>? _report;
  Map<String, int> _device = {};
  List<WebResource> _local = [];
  bool _loading = true, _denied = false, _error = false;
  StreamSubscription<User?>? _auth;
  bool get _sameUser => FirebaseAuth.instance.currentUser?.uid == widget.user.uid;

  @override
  void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid != widget.user.uid && mounted) {
        setState(() { _report = null; _denied = true; _loading = false; });
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (!mounted || !_sameUser) return;
    try {
      final cached = await IndexAdminCache.report(widget.user.uid);
      if (!mounted || !_sameUser) return;
      // Device-only statistics can load in parallel with the remote request.
      final localFuture = Future.wait<Object>([
        IndexAdminService.deviceCooldowns(),
        WebResourceService.instance.cachedLiveResources(),
      ]);
      if (cached != null) {
        setState(() { _report = cached.report; _denied = false; _error = false; });
      }
      final local = await localFuture;
      if (!mounted || !_sameUser) return;
      setState(() {
        _device = local[0] as Map<String, int>;
        _local = local[1] as List<WebResource>;
      });
      if (!force && cached?.fresh == true) return;
      final report = await IndexAdminService.request(widget.user);
      if (!mounted || !_sameUser) return;
      setState(() {
        _report = report;
        _denied = report == null;
        _error = false;
      });
    } catch (_) {
      if (!mounted || !_sameUser) return;
      if (_report != null) {
        showMessage(context, 'Could not refresh report. Showing saved data.', error: true);
      } else {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _sameUser) setState(() => _loading = false);
    }
  }

  void _refresh() {
    if (_loading || !_sameUser) return;
    setState(() { _loading = true; _error = false; });
    unawaited(_load(force: true));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Search index monitor'), actions: [
      IconButton(onPressed: _loading ? null : _refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh report'),
    ]),
    body: !_sameUser || _denied ? const Center(child: Text('Admin access required.')) :
      _report != null ? _ReportBody(report: _report!, device: _device, local: _local) :
      _loading ? const Center(child: CircularProgressIndicator()) :
      Center(child: TextButton(onPressed: _refresh,
        child: Text(_error ? 'Report unavailable. Retry' : 'Refresh report'))),
  );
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
  const _ReportBody({required this.report, required this.device, required this.local});
  final Map<String,dynamic> report;
  final Map<String,int> device;
  final List<WebResource> local;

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
        _MetricRow(label: 'Total indexed', value: '${latest['total'] ?? 0}'),
        _MetricRow(label: 'New in latest run', value: '${latest['added'] ?? 0}'),
        _MetricRow(label: 'Updated / removed', value: '${latest['updated'] ?? 0} / ${latest['removed'] ?? 0}'),
        _MetricRow(label: 'PDFs / images / pages',
          value: '${formats['pdf'] ?? 0} / ${formats['image'] ?? 0} / ${formats['page'] ?? 0}'),
      ]),
      SectionCard(icon: Icons.shield_outlined, title: 'Source status', children: [
        _MetricRow(label: 'Hosts monitored', value: '${hosts.length}'),
        _MetricRow(label: 'Active crawler cooldowns', value: '${blocked.length}'),
        _MetricRow(label: 'Hosts with source failures', value: '${failed.length}'),
        Text('403 = access refused; 429 = rate limited. A failed source is not necessarily blocked.',
          style: Theme.of(context).textTheme.bodySmall),
        SectionCardRows(children: [
          AppActionRow(icon: Icons.block, title: 'Blocked / rate-limited hosts (${blocked.length})',
            onTap: () => _openList(context, 'Crawler cooldowns', blocked, _hostRow)),
          AppActionRow(icon: Icons.language, title: 'All source hosts (${hosts.length})',
            onTap: () => _openList(context, 'Source hosts', hosts, _hostRow)),
        ]),
        for (final row in browser)
          _MetricRow(label: 'Browser crawler · ${row['status']}', value: _date(row['lastAttempt'])),
      ]),
      SectionCard(icon: Icons.phone_android, title: 'This device', children: [
        if (device.isEmpty) const Text('No active local cooldowns.')
        else for (final e in device.entries)
          _MetricRow(label: e.key, value: _date(e.value, millis: true)),
        _MetricRow(label: 'Cached live resources', value: '${local.length}'),
        SectionCardRows(children: [
          AppActionRow(icon: Icons.folder_open_outlined, title: 'Review local discoveries',
            onTap: () => _openList(context, 'Local discoveries', [
              for (final row in local) {
                'title': row.title, 'url': row.url, 'publisher': row.publisher, 'format': row.format,
                'indexedAt': (DateTime.tryParse(row.checkedAt ?? '')?.millisecondsSinceEpoch ?? 0) ~/ 1000,
              },
            ], _resourceRow)),
        ]),
        Text('Local search cooldowns and cached discoveries are separate from scheduled crawler access.',
          style: Theme.of(context).textTheme.bodySmall),
      ]),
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
      Widget Function(BuildContext, Map<String,dynamic>) row) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ReviewList(title: title, rows: rows, row: row)));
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
        row['format'] == 'image' ? Icons.image_outlined : Icons.language),
      title: Text('${row['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${row['publisher']} · ${row['format']} · ${_date(row['indexedAt'])}'),
      trailing: const Icon(Icons.open_in_new),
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

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
    Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
    Flexible(child: Text(value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.titleSmall)),
  ]);
}

class _ReviewList extends StatelessWidget {
  const _ReviewList({required this.title, required this.rows, required this.row});
  final String title;
  final List<Map<String,dynamic>> rows;
  final Widget Function(BuildContext, Map<String,dynamic>) row;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: rows.isEmpty ? const Center(child: Text('Nothing recorded.')) :
      ListView.builder(padding: const EdgeInsets.all(12), itemCount: rows.length,
        itemBuilder: (context, i) => Card(child: row(context, rows[i]))),
  );
}
