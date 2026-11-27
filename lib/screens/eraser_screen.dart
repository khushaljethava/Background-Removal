import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';
import '../core/constants/app_constants.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/admob_service.dart';
import '../services/app_state_service.dart';
import '../services/eraser_mask.dart';
import '../services/image_processing_service.dart';
import '../services/inpaint_service.dart';
import 'editor_screen.dart';

/// Magic eraser: brush over anything, erase it on the phone, repeat, then
/// save, share or remove the background next.
class EraserScreen extends StatefulWidget {
  final File imageFile;
  final Inpaint? inpaint;
  final EditorIo io;

  /// Frees the eraser model (default: closes the MI-GAN session) before the
  /// background model runs, so low-memory phones don't hold both.
  final Future<void> Function()? releaseModel;

  const EraserScreen({
    super.key,
    required this.imageFile,
    this.inpaint,
    this.io = const EditorIo(),
    this.releaseModel,
  });

  @override
  State<EraserScreen> createState() => _EraserScreenState();
}

class _EraserScreenState extends State<EraserScreen> {
  static const int _maxUndo = 5;

  img.Image? _image;
  ui.Image? _display;
  EraserMask? _mask;
  // Previous images as temp PNGs, written in the background after each erase.
  final List<Future<File>> _undo = [];
  final List<List<Offset>> _strokes = []; // image-space, for the overlay
  final List<Offset> _live = []; // current stroke, child space
  final Set<int> _pointers = {};
  final TransformationController _zoom = TransformationController();
  double _brushPx = 40;
  String? _busy;
  bool _unsaved = false;

  bool get _usingDefault => widget.inpaint == null;
  Inpaint get _inpaint => widget.inpaint ?? InpaintService().inpaint;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _display?.dispose();
    _zoom.dispose();
    for (final f in _undo) {
      f.then((f) => f.delete()).ignore();
    }
    if (_usingDefault) InpaintService().close();
    super.dispose();
  }

  Future<void> _load() async {
    final im = await ImageProcessingService.loadImage(widget.imageFile,
        maxDimension: AppConstants.maxOutputDimension);
    await _setImage(im);
    if (mounted) setState(() => _mask = EraserMask(im.width, im.height));
  }

  Future<void> _setImage(img.Image im) async {
    final rgba =
        im.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        rgba, im.width, im.height, ui.PixelFormat.rgba8888, done.complete);
    final next = await done.future;
    if (!mounted) {
      next.dispose();
      return;
    }
    setState(() {
      _display?.dispose();
      _display = next;
      _image = im;
    });
  }

  // --- Painting -------------------------------------------------------------

  void _down(PointerDownEvent e) {
    _pointers.add(e.pointer);
    setState(() {
      _live.clear();
      if (_pointers.length == 1) _live.add(e.localPosition);
    });
  }

  void _move(PointerMoveEvent e) {
    if (_pointers.length != 1 || _live.isEmpty) return;
    setState(() => _live.add(e.localPosition));
  }

  void _up(PointerEvent e, Size child) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty || _live.isEmpty || _mask == null) {
      setState(_live.clear);
      return;
    }
    final toImg = _mask!.width / child.width;
    final pts = [for (final p in _live) p * toImg];
    final radius =
        math.max(1.0, _brushPx / 2 / _zoom.value.getMaxScaleOnAxis() * toImg);
    _mask!.addStroke(pts, radius);
    setState(() {
      _strokes.add(pts);
      _live.clear();
    });
  }

  void _clear() => setState(() {
        _mask?.clear();
        _strokes.clear();
      });

  // --- Actions --------------------------------------------------------------

  Future<void> _erase() async {
    final l = AppLocalizations.of(context);
    final image = _image!, mask = _mask!;
    setState(() => _busy = l.erasing);
    try {
      final result = await _inpaint(
          image, mask.dilated(holeDilation(image.width, image.height)));
      // Show the result first; the undo copy is written in the background.
      _undo.add(_writeBackup(image));
      if (_undo.length > _maxUndo) {
        _undo.removeAt(0).then((f) => f.delete()).ignore();
      }
      await _setImage(result);
      _clear();
      _unsaved = true;
      HapticFeedback.mediumImpact();
    } catch (e) {
      debugPrint('Erase failed: $e');
      _snack(l.eraseFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<File> _writeBackup(img.Image image) async {
    final f = File(
        '${Directory.systemTemp.path}/bg_removed_undo_${DateTime.now().microsecondsSinceEpoch}.png');
    await f.writeAsBytes(await compute(img.encodePng, image));
    return f;
  }

  Future<void> _undoLast() async {
    if (_undo.isEmpty) return;
    final f = await _undo.removeLast();
    final im = await compute(img.decodePng, await f.readAsBytes());
    f.delete().ignore();
    if (im != null) await _setImage(im);
    _clear();
    _unsaved = _undo.isNotEmpty;
  }

  Future<File> _writeTemp({required bool jpeg}) async {
    final im = _image!;
    final bytes = jpeg
        ? await compute((im) => img.encodeJpg(im.$1, quality: im.$2),
            (im, AppStateService().jpegQuality))
        : await compute(img.encodePng, im);
    final f = File(
        '${Directory.systemTemp.path}/bg_removed_${DateTime.now().microsecondsSinceEpoch}.${jpeg ? 'jpg' : 'png'}');
    await f.writeAsBytes(bytes);
    return f;
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = l.saving);
    try {
      final f = await _writeTemp(jpeg: true);
      try {
        await widget.io.saveToGallery(f.path);
      } catch (e) {
        debugPrint('Save failed: $e');
        _snack(l.saveFailed, error: true);
        return;
      }
      _unsaved = false;
      _snack(l.savedToPhotos);
      await AdMobService().afterSuccessfulSave();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _share() async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = l.preparing);
    try {
      final f = await _writeTemp(jpeg: true);
      await widget.io.share([XFile(f.path)]);
      _unsaved = false;
      await AdMobService().afterSuccessfulSave();
    } catch (e) {
      debugPrint('Share failed: $e');
      _snack(l.actionFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _removeBackgroundNext() async {
    setState(() => _busy = AppLocalizations.of(context).preparing);
    final f = await _writeTemp(jpeg: false); // lossless hand-over
    await (widget.releaseModel ?? InpaintService().close)();
    if (!mounted) return;
    setState(() => _busy = null);
    _unsaved = false;
    context.push(RouteNames.processing, extra: f);
  }

  Future<bool> _confirmLeave() async {
    if (!_unsaved) return true;
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.discardTitle),
        content: Text(l.discardBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: Text(l.discard)),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _close() async {
    if (await _confirmLeave() && mounted) {
      _unsaved = false;
      context.canPop() ? context.pop() : context.go(RouteNames.home);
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

  // --- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ready = _display != null && _mask != null && _busy == null;
    final painted = _strokes.isNotEmpty;

    return PopScope(
      canPop: !_unsaved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
              tooltip: l.cancel,
              onPressed: _busy == null ? _close : null,
              icon: const Icon(Icons.close)),
          title: Text(l.eraserTitle),
          actions: [
            IconButton(
              tooltip: l.undo,
              onPressed: _undo.isNotEmpty && ready ? _undoLast : null,
              icon: const Icon(Icons.undo),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            Expanded(child: _canvas(l)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(l.eraserHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                Row(children: [
                  Text(l.brushSize, style: theme.textTheme.bodySmall),
                  Expanded(
                    child: Slider(
                      value: _brushPx,
                      min: 10,
                      max: 120,
                      onChanged: (v) => setState(() => _brushPx = v),
                    ),
                  ),
                ]),
                Row(children: [
                  OutlinedButton(
                    onPressed: painted && ready ? _clear : null,
                    child: Text(l.clear),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: painted && ready ? _erase : null,
                      icon: const Icon(Icons.auto_fix_high),
                      label: Text(l.eraseButton),
                    ),
                  ),
                ]),
                Wrap(alignment: WrapAlignment.center, children: [
                  TextButton.icon(
                      onPressed: ready ? _save : null,
                      icon: const Icon(Icons.download),
                      label: Text(l.save)),
                  TextButton.icon(
                      onPressed: ready ? _share : null,
                      icon: const Icon(Icons.share_outlined),
                      label: Text(l.share)),
                  TextButton.icon(
                      onPressed: ready ? _removeBackgroundNext : null,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: Text(l.removeBackgroundNext)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _canvas(AppLocalizations l) {
    final display = _display;
    if (display == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, box) {
      final fit = applyBoxFit(
              BoxFit.contain,
              Size(display.width.toDouble(), display.height.toDouble()),
              box.biggest)
          .destination;
      return Stack(children: [
        InteractiveViewer(
          transformationController: _zoom,
          panEnabled: false, // one finger paints
          maxScale: 6,
          child: Center(
            child: SizedBox.fromSize(
              size: fit,
              child: Listener(
                key: const ValueKey('eraser-canvas'),
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: (e) => _up(e, fit),
                onPointerCancel: (e) => _up(e, fit),
                child: CustomPaint(
                  painter: _EraserPainter(
                    image: display,
                    strokes: _strokes,
                    live: List.of(_live),
                    brush: _brushPx / _zoom.value.getMaxScaleOnAxis(),
                    imageToChild: fit.width / display.width,
                    color: scheme.error.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_busy != null)
          Positioned.fill(
            child: ColoredBox(
              color: scheme.inverseSurface.withValues(alpha: 0.7),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(_busy!,
                      style: TextStyle(color: scheme.onInverseSurface)),
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.lock_outline,
                        size: 16, color: scheme.onInverseSurface),
                    const SizedBox(width: 6),
                    Text(l.happeningOnPhone,
                        style: TextStyle(color: scheme.onInverseSurface)),
                  ]),
                ]),
              ),
            ),
          ),
      ]);
    });
  }
}

class _EraserPainter extends CustomPainter {
  final ui.Image image;
  final List<List<Offset>> strokes; // image space
  final List<Offset> live; // child space
  final double brush; // child-space diameter
  final double imageToChild;
  final Color color;

  _EraserPainter({
    required this.image,
    required this.strokes,
    required this.live,
    required this.brush,
    required this.imageToChild,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium);
    final paint = Paint()
      ..color = color
      ..strokeWidth = brush
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    void draw(List<Offset> pts) {
      if (pts.isEmpty) return;
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, brush / 2, Paint()..color = color);
        return;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }

    for (final s in strokes) {
      draw([for (final p in s) p * imageToChild]);
    }
    draw(live);
  }

  @override
  bool shouldRepaint(_EraserPainter old) => true;
}
