import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:super_clipboard/super_clipboard.dart';
import '../core/app_info.dart';
import '../core/routing/route_names.dart';
import '../editor/edit_state.dart';
import '../editor/exporter.dart';
import '../editor/tools/background_sheet.dart';
import '../editor/tools/color_picker_sheet.dart';
import '../editor/tools/sizes_sheet.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/admob_service.dart';
import '../services/app_state_service.dart';
import '../services/image_processing_service.dart';
import '../services/photo_picker.dart';
import '../services/project_store.dart';
import '../widgets/checkerboard_painter.dart';
import 'touch_up_screen.dart';

/// Platform actions the editor needs; swapped out in tests.
class EditorIo {
  const EditorIo();

  Future<void> saveToGallery(String path) =>
      Gal.putImage(path, album: kAppName);

  Future<void> share(List<XFile> files) =>
      Share.shareXFiles(files, text: 'Made with $kAppName');

  /// Copies [png] to the clipboard; falls back to the share sheet where
  /// images can't go on the clipboard.
  Future<void> copyPng(Uint8List png) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) {
      final f = await _tempFile('png')
        ..writeAsBytesSync(png);
      await share([XFile(f.path)]);
      return;
    }
    await clipboard.write([DataWriterItem()..add(Formats.png(png))]);
  }

  Future<File?> pickBackgroundPhoto() =>
      const PhotoPicker().pickPhoto(ImageSource.gallery);
}

/// Temp export file; old ones are cleaned up at app start.
Future<File> _tempFile(String ext) async => File(
    '${Directory.systemTemp.path}/bg_removed_${DateTime.now().microsecondsSinceEpoch}.$ext');

/// Layered editor: background, shadow, outline, move/scale, touch up, crop,
/// sizes, and saving exactly what is on screen.
class EditorScreen extends StatefulWidget {
  final String projectId;
  final EditorIo io;
  final ProjectStore? store;

  const EditorScreen({
    super.key,
    required this.projectId,
    this.io = const EditorIo(),
    this.store,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  ProjectStore get _store => widget.store ?? ProjectStore.instance;

  Project? _project;
  EditHistory? _history;
  CompositionImages? _images;
  String? _loadedCutout, _loadedPhoto;
  bool _showOriginal = false;
  String? _busy;
  bool _deleted = false;
  Timer? _saveTimer;

  // Move/scale gesture baseline.
  EditState? _gestureStart;
  Offset _focalStart = Offset.zero;
  Size _previewSize = const Size(1, 1);

  EditState get _s => _history!.current;
  bool get _hasOriginal => _project?.hasOriginal ?? false;

  @override
  void initState() {
    super.initState();
    final p = _store.byId(widget.projectId);
    if (p == null) return;
    _project = p;
    _history = EditHistory(p.edit != null
        ? EditState.fromJson(p.edit!).copyWith(cutoutPath: p.cutoutPath)
        : EditState(cutoutPath: p.cutoutPath));
    _loadImages();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_history != null && !_deleted) {
      final keep = _s.cutoutPath;
      _persist().then((_) => _store.pruneCutouts(widget.projectId, keep: keep));
    }
    super.dispose();
  }

  // --- State & persistence -------------------------------------------------

  Future<void> _loadImages() async {
    final s = _s;
    try {
      final images = await loadCompositionImages(s,
          original: _hasOriginal ? File(_project!.originalPath!) : null);
      if (!mounted) return;
      setState(() {
        _images = images;
        _loadedCutout = s.cutoutPath;
        _loadedPhoto = s.background.photoPath;
      });
    } catch (e) {
      debugPrint('Editor could not load images: $e');
    }
  }

  void _afterChange() {
    if (_s.cutoutPath != _loadedCutout ||
        _s.background.photoPath != _loadedPhoto) {
      _loadImages();
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _persist);
  }

  /// Records [next] as an undo step (no-op if nothing changed).
  void _apply(EditState next) {
    setState(() => _history!.push(next));
    _afterChange();
  }

  void _undo() {
    setState(() => _history!.undo());
    HapticFeedback.lightImpact();
    _afterChange();
  }

  Future<void> _persist() => _store.saveEdit(widget.projectId,
      cutoutPath: _s.cutoutPath, edit: _s.toJson());

  // --- Gestures ------------------------------------------------------------

  void _onScaleStart(ScaleStartDetails d) {
    _gestureStart = _s;
    _focalStart = d.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final start = _gestureStart;
    if (start == null) return;
    final delta = d.localFocalPoint - _focalStart;
    setState(() => _history!.replaceCurrent(start.copyWith(
          subject: start.subject.copyWith(
            scale: (start.subject.scale * d.scale).clamp(0.2, 4.0),
            dx: start.subject.dx + delta.dx / _previewSize.width,
            dy: start.subject.dy + delta.dy / _previewSize.height,
          ),
        )));
  }

  void _onScaleEnd(ScaleEndDetails _) {
    final start = _gestureStart;
    _gestureStart = null;
    if (start == null) return;
    final end = _s;
    if (end == start) return;
    // One undo step for the whole gesture.
    _history!.replaceCurrent(start);
    _apply(end);
  }

  void _resetTransform() =>
      _apply(_s.copyWith(subject: _s.subject.copyWith(scale: 1, dx: 0, dy: 0)));

  // --- Tools ---------------------------------------------------------------

  Future<void> _chooseBackground() async {
    final choice = await showBackgroundSheet(context,
        current: _s.background, hasOriginal: _hasOriginal);
    if (!mounted || choice == null) return;
    switch (choice) {
      case LayerChoice(:final layer):
        _apply(_s.copyWith(background: layer));
      case CustomColorChoice():
        final c = await showColorPickerSheet(context,
            initial: _s.background.kind == BackgroundKind.color
                ? _s.background.color
                : null);
        if (c != null && mounted) {
          _apply(_s.copyWith(
              background:
                  BackgroundLayer(kind: BackgroundKind.color, color: c)));
        }
      case PhotoChoice():
        final f = await widget.io.pickBackgroundPhoto();
        if (f == null || !mounted) return;
        final path = await _store.importFile(widget.projectId, f);
        if (mounted) {
          _apply(_s.copyWith(
              background: BackgroundLayer(
                  kind: BackgroundKind.photo, photoPath: path)));
        }
    }
  }

  Future<void> _outline() async {
    final sub = _s.subject;
    if (!sub.outline) {
      _apply(_s.copyWith(subject: sub.copyWith(outline: true)));
      return;
    }
    // Second tap: colour choice (or turn off).
    final l = AppLocalizations.of(context);
    final picked = await showModalBottomSheet<(bool, int?)>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.outlineColour,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                    label: Text(l.auto),
                    onPressed: () => Navigator.pop(context, (true, null))),
                for (final c in [
                  0xFFFFFFFF,
                  0xFF222222,
                  0xFFF44336,
                  0xFFFFEB3B,
                  0xFF4CAF50,
                  0xFF2196F3,
                  0xFF9C27B0,
                ])
                  ActionChip(
                    label: const SizedBox(width: 8),
                    avatar: CircleAvatar(backgroundColor: Color(c), radius: 10),
                    onPressed: () => Navigator.pop(context, (true, c)),
                  ),
                ActionChip(
                    avatar: const Icon(Icons.close, size: 18),
                    label: Text(l.bgNone),
                    onPressed: () => Navigator.pop(context, (false, null))),
              ]),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (on, color) = picked;
    // SubjectLayer.copyWith can't clear a colour, so rebuild it.
    _apply(_s.copyWith(
        subject: SubjectLayer(
            scale: sub.scale,
            dx: sub.dx,
            dy: sub.dy,
            shadow: sub.shadow,
            outline: on,
            outlineColor: on ? color : sub.outlineColor)));
  }

  Future<void> _touchUp() async {
    final bytes = await File(_s.cutoutPath).readAsBytes();
    if (!mounted) return;
    final edited = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(builder: (_) => TouchUpScreen(cutoutPng: bytes)));
    if (edited == null || !mounted) return;
    final path = await _store.newCutoutVersion(widget.projectId, edited);
    if (mounted) _apply(_s.copyWith(cutoutPath: path));
  }

  Future<void> _crop() =>
      _run(AppLocalizations.of(context).preparing, () async {
        final cropped = await ImageProcessingService.cropToSubject(
            await File(_s.cutoutPath).readAsBytes());
        final path = await _store.newCutoutVersion(widget.projectId, cropped);
        if (!mounted) return;
        _apply(_s.copyWith(
            cutoutPath: path,
            subject: _s.subject.copyWith(scale: 1, dx: 0, dy: 0)));
      });

  // --- Export --------------------------------------------------------------

  bool get _preferJpeg => AppStateService().exportFormat == 'JPEG';

  Future<File> _render({required bool asJpeg, ExportPreset? preset}) async {
    final bytes = await exportComposition(_s, _images!,
        preset: preset,
        asJpeg: asJpeg,
        jpegQuality: AppStateService().jpegQuality);
    return (await _tempFile(asJpeg ? 'jpg' : 'png'))..writeAsBytesSync(bytes);
  }

  /// Runs [task] with a busy overlay; unexpected errors become a snackbar.
  Future<void> _run(String label, Future<void> Function() task) async {
    if (_busy != null || _images == null) return;
    final failed = AppLocalizations.of(context).actionFailed;
    setState(() => _busy = label);
    try {
      await task();
    } catch (e) {
      debugPrint('Editor action failed: $e');
      _snack(failed, error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _save({required bool asJpeg, ExportPreset? preset}) {
    final l = AppLocalizations.of(context);
    return _run(l.saving, () async {
      final file = await _render(asJpeg: asJpeg, preset: preset);
      try {
        await widget.io.saveToGallery(file.path);
      } catch (e) {
        debugPrint('Save to gallery failed: $e');
        _snack(l.saveFailed, error: true);
        return;
      }
      HapticFeedback.mediumImpact();
      _snack(preset == null ? l.savedToPhotos : l.presetSaved(preset.label));
      await AdMobService().afterSuccessfulSave();
    });
  }

  Future<void> _share() =>
      _run(AppLocalizations.of(context).preparing, () async {
        final file = await _render(asJpeg: _preferJpeg);
        await widget.io.share([XFile(file.path)]);
        await AdMobService().afterSuccessfulSave();
      });

  Future<void> _copy() {
    final l = AppLocalizations.of(context);
    return _run(l.preparing, () async {
      final file = await _render(asJpeg: false);
      await widget.io.copyPng(await file.readAsBytes());
      _snack(l.copied);
      await AdMobService().afterSuccessfulSave();
    });
  }

  Future<void> _sizes() async {
    final preset = await showSizesSheet(context);
    if (preset != null && mounted) {
      await _save(asJpeg: preset.whiteBackground, preset: preset);
    }
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline : Icons.check_circle,
            color: error ? scheme.errorContainer : scheme.primaryContainer),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ]),
    ));
  }

  // --- Project menu ---------------------------------------------------------

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.deleteProject),
        content: Text(l.deleteProjectBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: Text(l.delete)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _deleted = true;
    _saveTimer?.cancel();
    await _store.delete([widget.projectId]);
    if (mounted) _leave();
  }

  void _leave() =>
      context.canPop() ? context.pop() : context.go(RouteNames.home);

  // --- Build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_history == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l.projectMissing)),
      );
    }
    final enabled = _busy == null && _images != null;
    final favorite = _store.byId(widget.projectId)?.favorite ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
            tooltip: l.back,
            onPressed: _leave,
            icon: const Icon(Icons.arrow_back)),
        actions: [
          IconButton(
            tooltip: l.undo,
            onPressed: _history!.canUndo && enabled ? _undo : null,
            icon: const Icon(Icons.undo),
          ),
          PopupMenuButton<String>(
            tooltip: l.more,
            onSelected: (v) async {
              if (v == 'fav') {
                await _store.setFavorite(widget.projectId, !favorite);
                if (mounted) setState(() {});
              } else {
                _delete();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'fav',
                  child: Text(favorite ? l.unfavourite : l.favourite)),
              PopupMenuItem(value: 'delete', child: Text(l.deleteProject)),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _preview(l),
            ),
          ),
          if (_hasOriginal)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l.holdToSeeOriginal,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          _tools(l, enabled),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: enabled ? () => _save(asJpeg: _preferJpeg) : null,
                icon: const Icon(Icons.download),
                label: Text(l.save),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(alignment: WrapAlignment.center, children: [
              TextButton.icon(
                  onPressed: enabled ? _share : null,
                  icon: const Icon(Icons.share_outlined),
                  label: Text(l.share)),
              TextButton.icon(
                  onPressed: enabled ? _copy : null,
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(l.copy)),
              TextButton.icon(
                  onPressed: enabled ? () => _save(asJpeg: !_preferJpeg) : null,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(l.saveAs(_preferJpeg ? 'PNG' : 'JPG'))),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _preview(AppLocalizations l) {
    final images = _images;
    if (images == null) return const Center(child: CircularProgressIndicator());
    final size = images.cutoutSize;
    return Center(
      child: AspectRatio(
        aspectRatio: size.width / size.height,
        child: LayoutBuilder(builder: (context, box) {
          _previewSize = box.biggest;
          return GestureDetector(
            key: const ValueKey('editor-preview'),
            onScaleStart: _busy == null ? _onScaleStart : null,
            onScaleUpdate: _busy == null ? _onScaleUpdate : null,
            onScaleEnd: _busy == null ? _onScaleEnd : null,
            onDoubleTap: _s.isTransformed ? _resetTransform : null,
            onLongPressStart: _hasOriginal
                ? (_) => setState(() => _showOriginal = true)
                : null,
            onLongPressEnd: _hasOriginal
                ? (_) => setState(() => _showOriginal = false)
                : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(fit: StackFit.expand, children: [
                if (_s.background.kind == BackgroundKind.none)
                  const CheckerboardBackground(),
                CustomPaint(painter: CompositionPainter(_s, images)),
                if (_showOriginal)
                  Image.file(File(_project!.originalPath!),
                      fit: BoxFit.fill, cacheWidth: 1200),
                if (_busy != null)
                  ColoredBox(
                    color: Theme.of(context)
                        .colorScheme
                        .inverseSurface
                        .withValues(alpha: 0.7),
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(_busy!,
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onInverseSurface)),
                      ]),
                    ),
                  ),
              ]),
            ),
          );
        }),
      ),
    );
  }

  Widget _tools(AppLocalizations l, bool enabled) {
    final sub = _s.subject;
    Widget tool(IconData icon, String label, VoidCallback onTap,
            {bool selected = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilterChip(
            avatar: Icon(icon, size: 18),
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: enabled ? (_) => onTap() : null,
          ),
        );
    // Two visible rows rather than a scroller: every tool is discoverable.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        runSpacing: 4,
        children: [
          tool(Icons.format_color_fill, l.toolBackground, _chooseBackground,
              selected: _s.background.kind != BackgroundKind.none),
          tool(
              Icons.blur_on,
              l.toolShadow,
              () => _apply(
                  _s.copyWith(subject: sub.copyWith(shadow: !sub.shadow))),
              selected: sub.shadow),
          tool(Icons.border_outer, l.toolOutline, _outline,
              selected: sub.outline),
          tool(Icons.brush_outlined, l.toolTouchUp, _touchUp),
          tool(Icons.crop, l.toolCrop, _crop),
          tool(Icons.aspect_ratio, l.toolSizes, _sizes),
        ],
      ),
    );
  }
}
