import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/utils/file_size.dart';
import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:pdfrx/pdfrx.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/pdf_transfer.dart';
import '../../services/app_errors.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/pdf_page_counter.dart';
import '../widgets/note_tile.dart';
import '../widgets/pdf_double_tap_zoom.dart';
import '../widgets/pdf_reader_tap.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.note,
    required this.offlineService,
    this.localFilePath,
    this.onOfflineChanged,
    this.onSaved,
  });

  final PdfNote note;
  final OfflinePdfService offlineService;
  final String? localFilePath;
  final VoidCallback? onOfflineChanged;
  final ValueChanged<OfflineNoteMeta>? onSaved;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  final PdfViewerController _viewerController = PdfViewerController();
  final _doubleTapZoom = PdfDoubleTapZoom();
  String? _localPath;
  String? _tempPath;
  Uint8List? _premiumBytes;
  bool _loadingPdf = false;
  int _downloadedBytes = 0;
  int? _totalBytes;
  PdfTransfer? _viewerTransfer;
  String? _errorMsg;
  bool _saving = false;
  int _reloadNonce = 0;
  final _controlsVisible = ValueNotifier<bool>(false);
  Timer? _hideControls;
  bool _fullscreen = false;
  bool _activityScheduled = false;

  void _showControls() {
    if (!mounted || _fullscreen) return;
    _controlsVisible.value = true;
    _hideControls?.cancel();
    _hideControls = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) _controlsVisible.value = false;
    });
  }

  void _viewerMoved() {
    if (_activityScheduled || _fullscreen || !mounted) return;
    _activityScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activityScheduled = false;
      if (mounted) _showControls();
    });
  }

  void _toggleFullscreen() {
    if (!mounted) return;
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      _hideControls?.cancel();
      _controlsVisible.value = false;
    } else {
      _showControls();
    }
  }

  @override
  void initState() {
    super.initState();
    _viewerController.addListener(_viewerMoved);
    widget.offlineService.active.addListener(_accountChanged);
    _initPdf();
  }

  void _accountChanged() {
    if (!widget.offlineService.active.value) {
      _viewerTransfer?.cancel();
      if (mounted) setState(() { _localPath = null; _tempPath = null; _premiumBytes = null; });
    }
  }

  @override
  void dispose() {
    widget.offlineService.active.removeListener(_accountChanged);
    _hideControls?.cancel();
    _viewerController.removeListener(_viewerMoved);
    _controlsVisible.dispose();
    _viewerTransfer?.cancel();
    super.dispose();
  }

  Future<void> _initPdf() async {
    if (!mounted || !widget.offlineService.active.value) return;
    try {
      final meta = await widget.offlineService.getOfflineNote(widget.note.id);
      if (!mounted || !widget.offlineService.active.value) return;
      if (meta != null) {
        if (meta.isPremium || widget.note.isPremium) {
          setState(() { _loadingPdf = true; _errorMsg = null; });
          final bytes = await widget.offlineService.readPremiumFile(
            File(meta.filePath), meta.id, migrateLegacy: true,
          );
          if (!mounted || !widget.offlineService.active.value) return;
          setState(() {
            _premiumBytes = bytes;
            _localPath = meta.filePath;
            _loadingPdf = false;
          });
        } else {
          setState(() { _localPath = meta.filePath; _loadingPdf = false; _errorMsg = null; });
        }
        return;
      }
      final url = widget.note.resolvedPdfUrl;
      if (url == null || url.isEmpty) return;
      await _fetchToTempCache(url);
    } catch (e) {
      if (!mounted || !widget.offlineService.active.value) return;
      setState(() {
        _loadingPdf = false;
        _errorMsg = 'Could not open the saved PDF. Its device key or file may be unavailable. Remove the offline copy and download it again if retry fails.';
      });
    }
  }

  Future<void> _fetchToTempCache(String url) async {
    if (!mounted || !widget.offlineService.active.value) return;
    setState(() {
      _loadingPdf = true;
      _downloadedBytes = 0;
      _totalBytes = null;
      _errorMsg = null;
    });
    _viewerTransfer?.cancel();
    PdfTransfer? transfer;
    File? partial;

    try {
      final cacheDir = await widget.offlineService.temporaryDirectory();
      final safeId = sha256.convert(utf8.encode(widget.note.id)).toString();
      final premium = widget.note.isPremium;
      final cacheFile = File(p.join(cacheDir.path, premium ? '$safeId.npdf' : '$safeId.pdf'));

      if (premium && cacheFile.existsSync()) {
        try {
          final bytes = await widget.offlineService.readPremiumFile(cacheFile, widget.note.id);
          if (!mounted || !widget.offlineService.active.value) return;
          setState(() { _premiumBytes = bytes; _tempPath = cacheFile.path; _loadingPdf = false; });
          return;
        } catch (_) {
          widget.offlineService.requireActive();
          if (cacheFile.existsSync()) cacheFile.deleteSync();
        }
      }
      if (!premium && await cacheFile.exists() && await cacheFile.length() > 4) {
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

      if (!mounted || !widget.offlineService.active.value) return;
      await widget.offlineService.requireDownloadNetwork();
      if (!mounted || !widget.offlineService.active.value) return;
      final partFile = File('${cacheFile.path}.${widget.offlineService.sessionTag}.${identityHashCode(this)}.part');
      partial = partFile;
      late final PdfTransfer job;
      job = PdfTransfer(
        openClient: widget.offlineService.openClient,
        closeClient: widget.offlineService.closeClient,
        requireActive: widget.offlineService.requireActive,
        onChanged: () {
          if (mounted && widget.offlineService.active.value &&
              identical(_viewerTransfer, job)) {
            setState(() {
              _downloadedBytes = job.received;
              _totalBytes = job.total;
            });
          }
        },
      );
      transfer = job;
      _viewerTransfer = job;
      final result = await job.download(url, partial: partFile, premium: premium);
      widget.offlineService.requireActive();
      if (!mounted) return;
      final bytes = result.bytes;
      if (bytes != null) {
        await widget.offlineService.writePremiumFile(cacheFile, widget.note.id, bytes);
      } else {
        if (cacheFile.existsSync()) cacheFile.deleteSync();
        partFile.renameSync(cacheFile.path);
      }
      widget.offlineService.requireActive();
      widget.offlineService.pruneTemporary(cacheDir, keep: cacheFile.path);

      if (mounted) {
        setState(() {
          _downloadedBytes = result.length;
          _premiumBytes = bytes;
          _tempPath = cacheFile.path;
          _loadingPdf = false;
        });
      }
    } catch (e) {
      if (!mounted || !widget.offlineService.active.value) return;
      final msg = _friendlyError(e);
      setState(() {
        _loadingPdf = false;
        _errorMsg = msg;
      });
      showMessage(context, msg, error: true);
    } finally {
      try { if (partial != null && await partial.exists()) await partial.delete(); } catch (_) {}
      if (identical(_viewerTransfer, transfer)) _viewerTransfer = null;
    }
  }

  String _friendlyError(Object error) {
    if (error is AppFailure) return error.message;
    if (error is TimeoutException || error.toString().contains('TimeoutException')) {
      return 'PDF took too long to load. Check your internet and tap Retry.';
    }
    if (error is FormatException && error.message.contains('32 MB')) return error.message;
    return 'Could not load this PDF. Check sharing access or tap Retry.';
  }

  Future<void> _saveOffline() async {
    if (_saving || _loadingPdf || _errorMsg != null ||
        !widget.offlineService.active.value ||
        OfflinePdfService.isDownloading(widget.note.id)) return;
    if (_localPath != null) {
      showMessage(context, 'Already saved in Offline Library.');
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.offlineService.saveNoteOffline(
        widget.note, premiumBytes: _premiumBytes,
      );
      if (mounted && widget.offlineService.active.value) {
        setState(() => _localPath = saved.filePath);
      }
      if (widget.offlineService.active.value) {
        final onSaved = widget.onSaved;
        if (onSaved != null) {
          onSaved(saved);
        } else {
          widget.onOfflineChanged?.call();
          if (mounted) showMessage(context, 'Downloaded "${saved.title}"');
        }
      }
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not save this PDF offline. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.offlineService.active.value) {
      return Scaffold(appBar: AppBar(title: const Text('PDF')),
        body: const Center(child: Text('Account changed. Open the PDF again.')));
    }
    final activePath = _tempPath ?? _localPath;
    final hasLocalOffline = _localPath != null;
    final hasDocument = _premiumBytes != null || activePath != null;
    final colors = Theme.of(context).colorScheme;

    final header = AppBar(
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
          PdfDownloadIconButton(
            noteId: widget.note.id,
            isSavedOffline: hasLocalOffline,
            onPressed: _saving || _loadingPdf || _errorMsg != null
                ? null : _saveOffline,
          ),
        ],
      );
    final transfer = _viewerTransfer;
    final waiting = transfer?.phase == PdfTransferPhase.waiting;
    final retrying = transfer?.phase == PdfTransferPhase.retrying;
    final downloadingLabel = waiting ? 'Waiting for internet…' : 'Loading PDF…';
    final content = _loadingPdf
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    if (_totalBytes != null && _totalBytes! > 0) ...[
                      SizedBox(
                        width: 240,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: (_downloadedBytes / _totalBytes!).clamp(0, 1),
                            minHeight: 6,
                          ),
                        ),
                      ),
                      Text(
                        '$downloadingLabel ${((_downloadedBytes / _totalBytes!) * 100).clamp(0, 100).toStringAsFixed(0)}% (${formatFileSize(_downloadedBytes, kbDecimals: 0, showBytes: false)} / ${formatFileSize(_totalBytes!, kbDecimals: 0, showBytes: false)})',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ] else if (_downloadedBytes > 0) ...[
                      SizedBox(
                        width: 240,
                        child: LinearProgressIndicator(minHeight: 6,
                          value: waiting || retrying ? 0 : null),
                      ),
                      Text(
                        '$downloadingLabel ${formatFileSize(_downloadedBytes, kbDecimals: 0, showBytes: false)}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ] else ...[
                      if (waiting)
                        Icon(Icons.wifi_off_outlined,
                          size: 32, color: colors.primary)
                      else
                        const CircularProgressIndicator(),
                      Text(
                        downloadingLabel,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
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
                            _initPdf();
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : hasDocument
                  ? PdfPageCounter(
                      key: ValueKey('file-$activePath-$_reloadNonce'),
                      visible: _controlsVisible,
                      builder: (onReady, onPageChanged) {
                        final params = PdfViewerParams(
                          onViewerReady: (document, controller) {
                            _doubleTapZoom.reset();
                            onReady(document, controller);
                            _viewerMoved();
                          },
                          onPageChanged: onPageChanged,
                          onGeneralTap: (context, controller, details) {
                            final action = pdfReaderTapAction(
                              type: details.type,
                              hasSelection: controller.isReady &&
                                  controller.textSelectionDelegate.hasSelectedText,
                            );
                            // Use pdfrx's own selection state. Clearing it also
                            // dismisses the copy/select-all menu and handles.
                            // Do not change the viewer layout on this tap.
                            if (action == PdfReaderTapAction.clearSelection) {
                              unawaited(controller.textSelectionDelegate.clearTextSelection());
                              return true;
                            }
                            if (action == PdfReaderTapAction.zoom) {
                              if (controller.isReady) {
                                final zoom = _doubleTapZoom.next(
                                  current: controller.currentZoom,
                                  minimum: controller.minScale,
                                  maximum: controller.maxScale,
                                );
                                unawaited(controller.zoomOnLocalPosition(
                                  localPosition: details.localPosition,
                                  newZoom: zoom,
                                  duration: MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero : const Duration(milliseconds: 220),
                                ));
                              }
                              return true;
                            }
                            if (action == PdfReaderTapAction.fullscreen) {
                              _toggleFullscreen();
                              return true;
                            }
                            return false;
                          },
                          onInteractionStart: (_) => _showControls(),
                          onInteractionUpdate: (_) => _showControls(),
                          onInteractionEnd: (_) => _showControls(),
                          viewerOverlayBuilder: (context, size, handleLinkTap) => [
                            Positioned.fill(
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _controlsVisible,
                                builder: (context, visible, child) => IgnorePointer(
                                  ignoring: !visible,
                                  child: AnimatedOpacity(
                                    opacity: visible ? 1 : 0,
                                    duration: const Duration(milliseconds: 180),
                                    child: child,
                                  ),
                                ),
                                child: Stack(children: [
                            PdfViewerScrollThumb(
                              controller: _viewerController,
                              orientation: ScrollbarOrientation.right,
                              thumbSize: const Size(26, 48),
                              margin: 4,
                              thumbBuilder: (ctx, thumbSize, pageNumber, controller) =>
                                  Container(
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerHighest
                                      .withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colors.outlineVariant
                                        .withValues(alpha: 0.6),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.18),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: pageNumber != null
                                      ? Text(
                                          '$pageNumber',
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: colors.onSurface,
                                              ),
                                        )
                                      : Icon(
                                          Icons.drag_handle,
                                          size: 16,
                                          color: colors.onSurfaceVariant,
                                        ),
                                ),
                              ),
                            ),
                                ]),
                              ),
                            ),
                          ],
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
                        );
                        final bytes = _premiumBytes;
                        if (bytes != null) {
                          return PdfViewer.data(bytes,
                            sourceName: 'premium-${widget.offlineService.sessionTag}-${widget.note.id}-${identityHashCode(this)}-$_reloadNonce',
                            controller: _viewerController, params: params);
                        }
                        return PdfViewer.file(activePath!, controller: _viewerController, params: params);
                      },
                    )
                  : const EmptyState(
                      Icons.file_present_outlined,
                      'No PDF link is attached to this note.',
                    );
    final fullscreen = _fullscreen && hasDocument && !_loadingPdf && _errorMsg == null;
    const duration = Duration(milliseconds: 220);
    return Scaffold(
      body: SafeArea(
        child: ClipRect(
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: duration, curve: Curves.easeInOut,
                top: fullscreen ? 0 : kToolbarHeight,
                left: 0, right: 0, bottom: 0,
                child: Listener(
                  onPointerDown: (_) => _showControls(),
                  onPointerSignal: (_) => _showControls(),
                  child: content,
                ),
              ),
              AnimatedPositioned(
                duration: duration, curve: Curves.easeInOut,
                top: fullscreen ? -kToolbarHeight : 0,
                left: 0, right: 0, height: kToolbarHeight,
                child: IgnorePointer(ignoring: fullscreen,
                  child: ExcludeSemantics(excluding: fullscreen, child: header),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
