import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/pdf_page_counter.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.note,
    required this.offlineService,
    this.localFilePath,
    this.onOfflineChanged,
  });

  final PdfNote note;
  final OfflinePdfService offlineService;
  final String? localFilePath;
  final VoidCallback? onOfflineChanged;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  String? _localPath;
  String? _tempPath;
  bool _loadingPdf = false;
  String? _errorMsg;
  bool _saving = false;
  int _reloadNonce = 0;

  @override
  void initState() {
    super.initState();
    _localPath = widget.localFilePath;
    _initPdf();
  }

  Future<void> _initPdf() async {
    if (_localPath == null) {
      final meta = await widget.offlineService.getOfflineNote(widget.note.id);
      if (mounted && meta != null) {
        setState(() => _localPath = meta.filePath);
        return;
      }
    } else {
      return;
    }

    final url = widget.note.resolvedPdfUrl;
    if (url == null || url.isEmpty) return;
    await _fetchToTempCache(url);
  }

  Future<void> _fetchToTempCache(String url) async {
    setState(() {
      _loadingPdf = true;
      _errorMsg = null;
    });
    try {
      final tmpDir = await getTemporaryDirectory();
      final cacheDir = Directory(p.join(tmpDir.path, 'pdf_cache'));
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      final safeId = widget.note.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final cacheFile = File(p.join(cacheDir.path, '$safeId.pdf'));

      if (await cacheFile.exists() && await cacheFile.length() > 4) {
        final head = await cacheFile.openRead(0, 4).first;
        if (String.fromCharCodes(head) == '%PDF') {
          if (mounted) {
            setState(() {
              _tempPath = cacheFile.path;
              _loadingPdf = false;
            });
          }
          return;
        }
      }

      var response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));

      // Handle Google Drive virus-scan confirmation page for larger PDFs.
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          !_looksLikePdf(response.bodyBytes) &&
          url.contains('drive.google.com')) {
        final html = response.body;
        final confirmMatch = RegExp(r'confirm=([0-9A-Za-z_-]+)').firstMatch(html);
        final uuidMatch = RegExp(r'uuid=([0-9A-Za-z_-]+)').firstMatch(html);
        final idMatch = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(url);
        if (idMatch != null) {
          final confirm = confirmMatch?.group(1) ?? 't';
          final uuidPart = uuidMatch != null ? '&uuid=${uuidMatch.group(1)}' : '';
          final retryUri = Uri.parse(
            'https://drive.usercontent.google.com/download?id=${idMatch.group(1)}&export=download&confirm=$confirm$uuidPart',
          );
          response = await http
              .get(retryUri)
              .timeout(const Duration(seconds: 30));
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      if (!_looksLikePdf(response.bodyBytes)) {
        throw const FormatException('Not a valid PDF file');
      }

      await cacheFile.writeAsBytes(response.bodyBytes, flush: true);
      if (mounted) {
        setState(() {
          _tempPath = cacheFile.path;
          _loadingPdf = false;
        });
      }
    } catch (e) {
      final msg = _friendlyError(e);
      if (mounted) {
        setState(() {
          _loadingPdf = false;
          _errorMsg = msg;
        });
        showMessage(context, msg, error: true);
      }
    }
  }

  static bool _looksLikePdf(List<int> bytes) =>
      bytes.length >= 4 && String.fromCharCodes(bytes.sublist(0, 4)) == '%PDF';

  String _friendlyError(Object error) {
    if (error is TimeoutException || error.toString().contains('TimeoutException')) {
      return 'PDF took too long to load. Check your internet and tap Retry.';
    }
    return 'Could not load this PDF. Check sharing access or tap Retry.';
  }

  Future<void> _toggleOffline() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (_localPath != null) {
        await widget.offlineService.removeOfflineNote(widget.note.id);
        if (mounted) {
          setState(() => _localPath = null);
          showMessage(context, 'Removed from offline storage.');
        }
      } else {
        final saved = await widget.offlineService.saveNoteOffline(widget.note);
        if (mounted) {
          setState(() => _localPath = saved.filePath);
          showMessage(context, 'Saved offline inside NotesNav.');
        }
      }
      widget.onOfflineChanged?.call();
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not change offline storage. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activePath = _localPath ?? _tempPath;
    final hasLocalOffline = _localPath != null;
    final url = widget.note.resolvedPdfUrl;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Tooltip(
          message: widget.note.title,
          child: Text(
            widget.note.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: colors.onSurface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              onPressed: _toggleOffline,
              icon: Icon(
                hasLocalOffline
                    ? Icons.offline_pin
                    : Icons.download_for_offline_outlined,
              ),
              tooltip: hasLocalOffline ? 'Remove offline copy' : 'Save offline in app',
            ),
        ],
      ),
      body: _loadingPdf
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 14,
                children: [
                  const CircularProgressIndicator(),
                  Text(
                    'Loading PDF...',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            )
          : _errorMsg != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 14,
                      children: [
                        Icon(Icons.cloud_off_outlined, size: 48, color: colors.error),
                        Text(
                          _errorMsg!,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            if (url != null) _fetchToTempCache(url);
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : activePath != null
                  ? PdfPageCounter(
                      key: ValueKey('file-$activePath-$_reloadNonce'),
                      builder: (onReady, onPageChanged) => PdfViewer.file(
                        activePath,
                        params: PdfViewerParams(
                          onViewerReady: onReady,
                          onPageChanged: onPageChanged,
                        // Use normal platform fling physics, not the viewer's
                        // short default InteractiveViewer inertia. Swipe speed
                        // controls travel naturally, without a custom multiplier.
                        scrollPhysics: Theme.of(context).platform == TargetPlatform.android
                            ? const ClampingScrollPhysics()
                            : const BouncingScrollPhysics(),
                        errorBannerBuilder: (ctx, error, _, __) {
                          final msg = _friendlyError(error);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && ctx.mounted) showMessage(ctx, msg, error: true);
                          });
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 12,
                              children: [
                                Icon(Icons.picture_as_pdf_outlined,
                                    size: 48, color: colors.error),
                                Text(msg, textAlign: TextAlign.center),
                                FilledButton.icon(
                                  onPressed: () => setState(() => _reloadNonce++),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          );
                        },
                        ),
                      ),
                    )
                  : const EmptyState(
                      Icons.file_present_outlined,
                      'No PDF link is attached to this note.',
                    ),
    );
  }
}
