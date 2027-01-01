import '../../features/reading_progress/reading_position_store.dart';
import '../../features/reading_progress/reading_session.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/web_pdf_recents.dart';
import '../../services/pdf_transfer.dart';
import '../../services/app_errors.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/pdf_page_counter.dart';
import '../widgets/note_tile.dart';
import '../widgets/pdf_double_tap_zoom.dart';
import '../widgets/pdf_reader_tap.dart';
import '../widgets/pdf_loading_progress.dart';
import '../widgets/app_bottom_sheet.dart';
import '../../features/pdf_contents/pdf_contents_controller.dart';
import '../../features/pdf_contents/pdf_contents_sheet.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.note,
    required this.offlineService,
    this.localFilePath,
    this.linkedDocument = false,
    this.sheetPreview = false,
    this.localActions = const [],
    this.onOfflineChanged,
    this.onSaved,
    this.onOpened,
  });

  final PdfNote note;
  final OfflinePdfService offlineService;
  final String? localFilePath;
  final bool linkedDocument;
  final bool sheetPreview;
  final List<Widget Function(BuildContext)> localActions;
  final VoidCallback? onOfflineChanged;
  final ValueChanged<OfflineNoteMeta>? onSaved;
  final VoidCallback? onOpened;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> with WidgetsBindingObserver {
  late final ReadingSession _reading;
  final PdfViewerController _viewerController = PdfViewerController();
  final _contents = PdfContentsController();
  final _contentsReady = ValueNotifier(false);
  bool _contentsOpen = false;
  final _doubleTapZoom = PdfDoubleTapZoom();
  String? _localPath;
  String? _tempPath;
  Uint8List? _premiumBytes;
  bool _loadingPdf = false;
  final _progress = ValueNotifier<PdfLoadingSnapshot>(const (received: 0, total: null, phase: PdfTransferPhase.downloading));
  bool _opening = false;
  PdfTransfer? _viewerTransfer;
  String? _errorMsg;
  final _saving = ValueNotifier(false);
  int _reloadNonce = 0;
  final _controlsVisible = ValueNotifier<bool>(false);
  Timer? _hideControls;
  final _idleTime = Stopwatch();
  static const _hideDelay = Duration(milliseconds: 1500);
  void _openPdfLink(PdfLink link) {
    final url = link.url;
    if (url != null) {
      if (url.scheme == 'https' || url.scheme == 'http') {
        unawaited(launchUrl(url, mode: LaunchMode.externalApplication).catchError((_) => false));
      }
      return;
    }
    final dest = link.dest;
    if (dest != null && _viewerController.isReady) unawaited(_viewerController.goToDest(dest));
  }

  final _fullscreen = ValueNotifier(false);
  bool _activityScheduled = false;
  bool _reportedOpened = false;

  Future<void> _rememberOpened() async {
    final service = widget.offlineService;
    final note = widget.note;
    // Space tracks linked opens separately. Studio previews stay in PDF Studio.
    if (widget.linkedDocument) return;
    try {
      final size = await service.cachedPdfSize(note);
      if (!service.active.value) return;
      await WebPdfRecents(service.userId).remember(note, size, () => service.active.value);
    } catch (_) { /* Reading must not depend on history. */ }
  }

  void _showControls() {
    if (!mounted || _fullscreen.value) return;
    _controlsVisible.value = true;
    _idleTime..reset()..start();
    if (_hideControls?.isActive != true) _hideControls = Timer(_hideDelay, _hideIfIdle);
  }

  void _hideIfIdle() {
    if (!mounted || _fullscreen.value) return;
    final remaining = _hideDelay - _idleTime.elapsed;
    if (remaining > Duration.zero) {
      _hideControls = Timer(remaining, _hideIfIdle);
      return;
    }
    _idleTime.stop();
    _controlsVisible.value = false;
  }

  final _movedGate = Stopwatch()..start();

  void _viewerMoved() {
    if (_activityScheduled || _fullscreen.value || !mounted) return;
    if (_controlsVisible.value) {
      _idleTime.reset();
      return;
    }
    _activityScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activityScheduled = false;
      if (mounted) _showControls();
    });
  }

  void _toggleFullscreen() {
    if (!mounted) return;
    _fullscreen.value = !_fullscreen.value;
    if (_fullscreen.value) {
      _hideControls?.cancel();
      _controlsVisible.value = false;
    } else {
      _showControls();
    }
  }

  @override
  void initState() {
    super.initState();
    final service = widget.offlineService;
    _reading = ReadingSession(store: ReadingPositionStore(service.userId),
      documentId: widget.note.id, active: () => service.active.value);
    WidgetsBinding.instance.addObserver(this);
    _viewerController.addListener(_viewerMoved);
    widget.offlineService.active.addListener(_accountChanged);
    widget.offlineService.accessRevision.addListener(_accessChanged);
    _initPdf();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_reading.flush());
  }

  bool get _hasNoteAccess => widget.linkedDocument ||
      widget.offlineService.canUseNote(widget.note);

  void _accessChanged() {
    if (_hasNoteAccess) return;
    _reading.cancel();
    _viewerTransfer?.cancel();
    _contents.reset();
    _contentsReady.value = false;
    if (mounted) setState(() {
      _localPath = null;
      _tempPath = null;
      _premiumBytes = null;
      _loadingPdf = false;
      _errorMsg = 'PDF access has changed. Reopen it from the notes list.';
    });
  }

  void _accountChanged() {
    if (!widget.offlineService.active.value) {
      _reading.cancel();
      _viewerTransfer?.cancel();
      _contents.reset();
      _contentsReady.value = false;
      if (mounted) setState(() { _localPath = null; _tempPath = null; _premiumBytes = null; });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reading.close();
    widget.offlineService.active.removeListener(_accountChanged);
    widget.offlineService.accessRevision.removeListener(_accessChanged);
    _hideControls?.cancel();
    _viewerController.removeListener(_viewerMoved);
    _controlsVisible.dispose();
    _progress.dispose();
    _fullscreen.dispose();
    _saving.dispose();
    _contents.dispose();
    _contentsReady.dispose();
    _viewerTransfer?.cancel();
    super.dispose();
  }

  Future<void> _openContents() async {
    if (_contentsOpen || !_contents.ready || !_viewerController.isReady ||
        !widget.offlineService.active.value) return;
    _contentsOpen = true;
    try {
      unawaited(_contents.load(accountScope: widget.offlineService.scope,
        filePath: _tempPath ?? _localPath,
        protected: widget.note.isPremium || _premiumBytes != null));
      final entry = await showPdfContentsSheet(context, _contents);
      if (!mounted || !widget.offlineService.active.value || !_viewerController.isReady ||
          !_contents.ready || entry == null) return;
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero : const Duration(milliseconds: 250);
      if (entry.destination != null) {
        await _viewerController.goToDest(entry.destination, duration: duration);
      } else if (entry.rect != null) {
        await _viewerController.goToRectInsidePage(pageNumber: entry.page, rect: entry.rect!,
          anchor: PdfPageAnchor.topCenter, duration: duration);
      } else {
        await _viewerController.goToPage(pageNumber: entry.page,
          anchor: PdfPageAnchor.topCenter, duration: duration);
      }
      _showControls();
    } catch (_) {
      if (mounted && widget.offlineService.active.value) {
        showMessage(context, 'Could not navigate to that heading.', error: true);
      }
    } finally {
      _contents.cancel();
      _contentsOpen = false;
    }
  }

  void _retryViewer() {
    _reading.viewerReset();
    _contents.reset();
    _contentsReady.value = false;
    setState(() => _reloadNonce++);
  }

  Future<void> _initPdf() async {
    if (_opening || !mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
    _opening = true;
    _progress.value = const (received: 0, total: null, phase: PdfTransferPhase.downloading);
    setState(() { _loadingPdf = true; _errorMsg = null; });
    try {
      await _reading.prepare();
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      if (widget.linkedDocument) {
        final path = widget.localFilePath;
        if (path == null || !await File(path).exists()) throw const FormatException('Linked PDF unavailable.');
        if (mounted && widget.offlineService.active.value) {
          setState(() { _localPath = path; _loadingPdf = false; });
        }
        return;
      }
      final meta = await widget.offlineService.getOfflineNote(widget.note.id);
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      if (meta != null) {
        if (meta.isPremium || widget.note.isPremium) {
          final bytes = await widget.offlineService.readPremiumFile(
            File(meta.filePath), meta.id, migrateLegacy: true,
          );
          if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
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
      await _fetchToTempCache();
    } catch (e) {
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      setState(() {
        _loadingPdf = false;
        _errorMsg = widget.linkedDocument ? 'Linked PDF unavailable. Return to Library Space and locate the file again.' : 'Could not open the saved PDF. Its device key or file may be unavailable. Remove the offline copy and download it again if retry fails.';
      });
    } finally {
      _opening = false;
    }
  }

  Future<void> _fetchToTempCache() async {
    if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;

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
          if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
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
          // Recently opened documents remain fresh under the existing cache policy.
          try { await cacheFile.setLastModified(DateTime.now()); } catch (_) {}
          if (mounted && widget.offlineService.active.value) {
            setState(() {
              _tempPath = cacheFile.path;
              _loadingPdf = false;
            });
          }
          return;
        }
      }

      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      await widget.offlineService.requireDownloadNetwork();
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      final url = await widget.offlineService.resolveDownloadUrl(widget.note);
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
      final partFile = File('${cacheFile.path}.${widget.offlineService.sessionTag}.${identityHashCode(this)}.part');
      partial = partFile;
      late final PdfTransfer job;
      job = PdfTransfer(
        openClient: widget.offlineService.openClient,
        closeClient: widget.offlineService.closeClient,
        requireActive: () => widget.offlineService.requireNoteAccess(widget.note),
        onChanged: () {
          if (mounted && widget.offlineService.active.value &&
              identical(_viewerTransfer, job)) {
            _progress.value = (received: job.received, total: job.total, phase: job.phase);
          }
        },
      );
      transfer = job;
      _viewerTransfer = job;
      final result = await job.download(url, partial: partFile, premium: premium);
      widget.offlineService.requireNoteAccess(widget.note);
      if (!mounted) return;
      final bytes = result.bytes;
      if (bytes != null) {
        await widget.offlineService.writePremiumFile(cacheFile, widget.note.id, bytes);
      } else {
        if (cacheFile.existsSync()) cacheFile.deleteSync();
        partFile.renameSync(cacheFile.path);
      }
      widget.offlineService.requireNoteAccess(widget.note);
      await widget.offlineService.pruneTemporary(cacheDir, keep: cacheFile.path);

      if (mounted && _hasNoteAccess) {
        setState(() {
          _premiumBytes = bytes;
          _tempPath = cacheFile.path;
          _loadingPdf = false;
        });
      }
    } catch (e) {
      if (!mounted || !widget.offlineService.active.value || !_hasNoteAccess) return;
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
    if (_saving.value || _loadingPdf || _errorMsg != null ||
        !widget.offlineService.active.value ||
        OfflinePdfService.isDownloading(widget.note.id)) return;
    if (_localPath != null) {
      showMessage(context, 'Already saved in Offline Library.');
      return;
    }
    _saving.value = true;
    try {
      final saved = await widget.offlineService.saveNoteOffline(
        widget.note, premiumBytes: _premiumBytes,
      );
      if (mounted && widget.offlineService.active.value) {
        // Keep displaying the same document; only the toolbar needs to update.
        _localPath = saved.filePath;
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
      if (mounted) _saving.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.offlineService.active.value) {
      return Scaffold(appBar: AppBar(title: const Text('PDF')),
        body: const Center(child: Text('Account changed. Open the PDF again.')));
    }
    if (!_hasNoteAccess) {
      return Scaffold(appBar: AppBar(title: const Text('PDF')),
        body: const Center(child: Text('PDF access has changed. Reopen it from the notes list.')));
    }
    final activePath = _tempPath ?? _localPath;
    final hasDocument = _premiumBytes != null || activePath != null;
    final colors = Theme.of(context).colorScheme;

    final header = AppBar(
        automaticallyImplyLeading: !widget.sheetPreview,
        titleSpacing: widget.sheetPreview ? 16 : 4,
        actionsPadding: const EdgeInsets.only(right: 4),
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
          if (hasDocument) ValueListenableBuilder<bool>(
            valueListenable: _contentsReady,
            builder: (_, ready, __) => IconButton(
              tooltip: 'Table of Contents', icon: const Icon(Icons.format_list_bulleted),
              onPressed: ready ? _openContents : null,
            ),
          ),
          if (widget.linkedDocument) ...widget.localActions.map((action) => action(context)),
          if (!widget.linkedDocument) ValueListenableBuilder<bool>(
            valueListenable: _saving,
            builder: (context, saving, _) => PdfDownloadIconButton(
              noteId: widget.note.id,
              isSavedOffline: _localPath != null,
              onPressed: saving || _loadingPdf || _errorMsg != null
                  ? null : _saveOffline,
            ),
          ),
        ],
      );
    final content = _loadingPdf
          ? PdfLoadingProgress(progress: _progress)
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
                          calculateInitialPageNumber: (document, _) =>
                            _reading.initialPage(document.pages.length),
                          backgroundColor: Colors.white,
                          // Avoid excessive PDF raster jobs and memory pressure on
                          // smaller Android devices while keeping visible pages sharp.
                          interactionEndFrictionCoefficient: 0.000006,
                          verticalCacheExtent: Theme.of(context).platform == TargetPlatform.android ? 1.0 : 1.5,
                          maxImageBytesCachedOnMemory: Theme.of(context).platform == TargetPlatform.android
                            ? 96 * 1024 * 1024 : 128 * 1024 * 1024,
                          // No per-page blurred shadow is painted on every frame.
                          pageDropShadow: null,
                          // Notes PDFs carry invisible YouTube links on topic headings.
                          // Transparent so the page looks unchanged; text URLs stay plain text.
                          linkHandlerParams: PdfLinkHandlerParams(
                            linkColor: Colors.transparent,
                            linkHoverColor: Colors.transparent,
                            enableAutoLinkDetection: false,
                            onLinkTap: _openPdfLink,
                          ),
                          // Quick page previews are drawn at a modest size so scrolling stays
                          // smooth. The viewer sharpens the visible area once scrolling stops.
                          getPageRenderingScale: (context, page, controller, estimatedScale) =>
                            estimatedScale > 1.6 ? 1.6 : estimatedScale,
                          customizeContextMenuItems: (params, items) {
                            if (!params.textSelectionDelegate.hasSelectedText) items.clear();
                          },
                          onViewerReady: (document, controller) {
                            _doubleTapZoom.reset();
                            onReady(document, controller);
                            if (mounted && widget.offlineService.active.value) {
                              _reading.ready(document.pages.length);
                              _contents.attach(document);
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && widget.offlineService.active.value && _contents.ready) {
                                  _contentsReady.value = true;
                                }
                              });
                            }
                            if (!_reportedOpened && mounted && widget.offlineService.active.value) {
                              _reportedOpened = true;
                              unawaited(_rememberOpened());
                              widget.onOpened?.call();
                            }
                            _viewerMoved();
                          },
                          onPageChanged: (page) {
                            onPageChanged(page);
                            _reading.pageChanged(page);
                          },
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
                          onInteractionUpdate: (_) {
                            // At most a few checks a second while the finger moves.
                            if (_movedGate.elapsedMilliseconds < 250) return;
                            _movedGate.reset();
                            _viewerMoved();
                          },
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
                                child: RepaintBoundary(child: Stack(children: [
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
                                ])),
                              ),
                            ),
                          ],
                        // Use normal platform fling physics, not the viewer's
                        // short default InteractiveViewer inertia. Swipe speed
                        // controls travel naturally, without a custom multiplier.
                        scrollPhysics: Theme.of(context).platform == TargetPlatform.android
                            ? const _ReaderScrollPhysics()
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
                                  onPressed: _retryViewer,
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
    const duration = Duration(milliseconds: 220);
    // Reuse the document and toolbar widgets while only their positions change.
    final reader = RepaintBoundary(child: Listener(
      onPointerDown: (_) => _showControls(),
      onPointerSignal: (_) => _showControls(),
      child: widget.sheetPreview ? SheetEdgeDragRegion(
        atTop: () {
          final controller = _viewerController;
          if (!controller.isReady || controller.textSelectionDelegate.hasSelectedText) return false;
          return controller.visibleRect.top * controller.currentZoom <= 1;
        },
        child: content,
      ) : content,
    ));
    return Scaffold(
      body: SafeArea(
        top: !widget.sheetPreview,
        child: ClipRect(
          child: ValueListenableBuilder<bool>(
            valueListenable: _fullscreen,
            builder: (context, requested, _) {
              final fullscreen = requested && hasDocument && !_loadingPdf && _errorMsg == null;
              return Stack(
            children: [
              AnimatedPositioned(
                duration: duration, curve: Curves.easeInOut,
                top: fullscreen ? 0 : kToolbarHeight,
                left: 0, right: 0, bottom: 0,
                child: reader,
              ),
              AnimatedPositioned(
                duration: duration, curve: Curves.easeInOut,
                top: fullscreen ? -kToolbarHeight : 0,
                left: 0, right: 0, height: kToolbarHeight,
                child: IgnorePointer(ignoring: fullscreen,
                  child: ExcludeSemantics(excluding: fullscreen, child: IconButtonTheme(
                    data: IconButtonThemeData(style: IconButton.styleFrom(
                      minimumSize: const Size(44, 48), padding: const EdgeInsets.all(8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    )), child: header,
                  )),
                ),
              ),
            ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReaderScrollPhysics extends ClampingScrollPhysics {
  const _ReaderScrollPhysics({super.parent});

  @override
  _ReaderScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _ReaderScrollPhysics(parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      super.applyPhysicsToUserOffset(position, offset) * 1.12;

  @override
  double carriedMomentum(double existingVelocity) =>
      (super.carriedMomentum(existingVelocity) * 1.12)
          .clamp(-14000.0, 14000.0).toDouble();
}
