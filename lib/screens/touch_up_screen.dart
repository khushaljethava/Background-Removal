import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../l10n/gen/app_localizations.dart';
import '../services/image_processing_service.dart';
import '../widgets/checkerboard_painter.dart';

/// Touch up: erase / restore brush + edge softening.
///
/// Restore works because the result PNG keeps the original RGB under
/// transparent pixels; restoring just sets alpha back to 255.
/// Pops with the edited PNG bytes, or null if nothing changed.
class TouchUpScreen extends StatefulWidget {
  final Uint8List cutoutPng;
  const TouchUpScreen({super.key, required this.cutoutPng});

  @override
  State<TouchUpScreen> createState() => _TouchUpScreenState();
}

class _TouchUpScreenState extends State<TouchUpScreen> {
  Uint8List? _rgba; // straight-alpha RGBA, source of truth
  int _w = 0, _h = 0;
  ui.Image? _display;

  bool _erase = true;
  double _brushPx = 36; // on-screen diameter
  double _softness = 0;
  bool _busy = true;
  bool _dirty = false;

  final List<Uint8List> _undo = []; // alpha snapshots
  static const int _maxUndo = 15;

  final TransformationController _zoom = TransformationController();
  final List<Offset> _stroke = []; // child-space points
  final Set<int> _pointers = {};
  bool _strokeCancelled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (rgba, w, h) = await compute(_decodeRgba, widget.cutoutPng);
    _rgba = rgba;
    _w = w;
    _h = h;
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  static (Uint8List, int, int) _decodeRgba(Uint8List png) {
    var im = img.decodePng(png);
    if (im == null) throw Exception('Failed to decode result');
    if (im.numChannels != 4) im = im.convert(numChannels: 4);
    return (
      Uint8List.fromList(im.getBytes(order: img.ChannelOrder.rgba)),
      im.width,
      im.height
    );
  }

  Future<void> _refresh() async {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        _rgba!, _w, _h, ui.PixelFormat.rgba8888, completer.complete);
    final next = await completer.future;
    if (!mounted) return next.dispose();
    setState(() {
      _display?.dispose();
      _display = next;
    });
  }

  Uint8List _alphaSnapshot() {
    final a = Uint8List(_w * _h);
    for (int i = 0; i < a.length; i++) {
      a[i] = _rgba![i * 4 + 3];
    }
    return a;
  }

  void _writeAlpha(Uint8List a) {
    for (int i = 0; i < a.length; i++) {
      _rgba![i * 4 + 3] = a[i];
    }
  }

  void _pushUndo() {
    if (_undo.length >= _maxUndo) _undo.removeAt(0);
    _undo.add(_alphaSnapshot());
  }

  Future<void> _undoLast() async {
    if (_undo.isEmpty) return;
    _writeAlpha(_undo.removeLast());
    await _refresh();
    HapticFeedback.lightImpact();
  }

  // --- Painting -----------------------------------------------------------

  double get _zoomScale => _zoom.value.getMaxScaleOnAxis();

  void _onDown(PointerDownEvent e) {
    _pointers.add(e.pointer);
    if (_pointers.length > 1) {
      // Second finger → pinch-zoom, discard the partial stroke.
      _strokeCancelled = true;
      setState(_stroke.clear);
      return;
    }
    _strokeCancelled = false;
    setState(() => _stroke
      ..clear()
      ..add(e.localPosition));
  }

  void _onMove(PointerMoveEvent e) {
    if (_pointers.length != 1 || _strokeCancelled) return;
    setState(() => _stroke.add(e.localPosition));
  }

  void _onUp(PointerEvent e, Size childSize) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty || _strokeCancelled || _stroke.isEmpty) {
      if (_pointers.isEmpty) setState(_stroke.clear);
      return;
    }
    _applyStroke(childSize);
  }

  Future<void> _applyStroke(Size childSize) async {
    final toImg = _w / childSize.width;
    final radius = math.max(1.0, _brushPx / 2 / _zoomScale * toImg);
    final value = _erase ? 0 : 255;
    _pushUndo();

    final pts = _stroke.map((p) => p * toImg).toList();
    final step = math.max(1.0, radius / 2);
    void stamp(Offset c) {
      final r2 = radius * radius;
      final x0 = math.max(0, (c.dx - radius).floor());
      final x1 = math.min(_w - 1, (c.dx + radius).ceil());
      final y0 = math.max(0, (c.dy - radius).floor());
      final y1 = math.min(_h - 1, (c.dy + radius).ceil());
      for (int y = y0; y <= y1; y++) {
        final dy = y - c.dy;
        for (int x = x0; x <= x1; x++) {
          final dx = x - c.dx;
          if (dx * dx + dy * dy <= r2) _rgba![(y * _w + x) * 4 + 3] = value;
        }
      }
    }

    stamp(pts.first);
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final n = ((b - a).distance / step).ceil();
      for (int k = 1; k <= n; k++) {
        stamp(Offset.lerp(a, b, k / n)!);
      }
    }
    _dirty = true;
    _stroke.clear();
    await _refresh();
  }

  // --- Edge softness ------------------------------------------------------

  Future<void> _applySoftness() async {
    if (_softness <= 0) return;
    setState(() => _busy = true);
    _pushUndo();
    // Slider 1–10 → radius as a fraction of image size (resolution-independent).
    final radius = math.max(1, (_softness * math.max(_w, _h) / 1000).round());
    final blurred = await ImageProcessingService.blurAlpha(
        _alphaSnapshot(), _w, _h, radius);
    _writeAlpha(blurred);
    _dirty = true;
    await _refresh();
    if (mounted) {
      setState(() {
        _busy = false;
        _softness = 0;
      });
    }
  }

  Future<void> _done() async {
    if (!_dirty) return Navigator.pop(context);
    setState(() => _busy = true);
    final png = await ImageProcessingService.rgbaToPng(_rgba!, _w, _h);
    if (mounted) Navigator.pop(context, png);
  }

  @override
  void dispose() {
    _display?.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l.cancel,
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
        title: Text(l.toolTouchUp),
        actions: [
          IconButton(
            tooltip: l.undo,
            onPressed: _undo.isEmpty || _busy ? null : _undoLast,
            icon: const Icon(Icons.undo),
          ),
          TextButton(
            onPressed: _busy ? null : _done,
            child: Text(l.done),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildCanvas()),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                          value: true,
                          icon: const Icon(Icons.auto_fix_off),
                          label: Text(l.erase)),
                      ButtonSegment(
                          value: false,
                          icon: const Icon(Icons.brush),
                          label: Text(l.restore)),
                    ],
                    selected: {_erase},
                    onSelectionChanged: (s) => setState(() => _erase = s.first),
                  ),
                  Row(children: [
                    Text(l.brushSize, style: theme.textTheme.bodySmall),
                    const SizedBox(width: 8),
                    const Icon(Icons.circle, size: 12),
                    Expanded(
                      child: Slider(
                        value: _brushPx,
                        min: 8,
                        max: 120,
                        label: '${_brushPx.round()}',
                        divisions: 28,
                        onChanged: (v) => setState(() => _brushPx = v),
                      ),
                    ),
                    const Icon(Icons.circle, size: 24),
                  ]),
                  Row(children: [
                    Text(l.softenEdges, style: theme.textTheme.bodySmall),
                    Expanded(
                      child: Slider(
                        value: _softness,
                        max: 10,
                        divisions: 10,
                        label: _softness.round().toString(),
                        onChanged:
                            _busy ? null : (v) => setState(() => _softness = v),
                      ),
                    ),
                    TextButton(
                      onPressed:
                          _softness > 0 && !_busy ? _applySoftness : null,
                      child: Text(l.apply),
                    ),
                  ]),
                  Text(
                    l.touchUpHint,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas() {
    final display = _display;
    if (display == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(builder: (context, constraints) {
      final fit = applyBoxFit(BoxFit.contain,
              Size(_w.toDouble(), _h.toDouble()), constraints.biggest)
          .destination;
      return Stack(
        children: [
          InteractiveViewer(
            transformationController: _zoom,
            panEnabled: false, // one finger is for painting
            maxScale: 6,
            child: Center(
              child: SizedBox.fromSize(
                size: fit,
                child: Listener(
                  key: const ValueKey('touch-up-canvas'),
                  onPointerDown: _onDown,
                  onPointerMove: _onMove,
                  onPointerUp: (e) => _onUp(e, fit),
                  onPointerCancel: (e) => _onUp(e, fit),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const CheckerboardBackground(),
                      CustomPaint(
                        painter: _TouchUpPainter(
                          eraseColor: Theme.of(context).colorScheme.error,
                          restoreColor: Theme.of(context).colorScheme.primary,
                          image: display,
                          stroke: List.of(_stroke),
                          strokeWidth: _brushPx / _zoomScale,
                          erase: _erase,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: colorSchemeScrim(context),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      );
    });
  }
}

class _TouchUpPainter extends CustomPainter {
  final ui.Image image;
  final List<Offset> stroke;
  final double strokeWidth;
  final bool erase;
  final Color eraseColor;
  final Color restoreColor;

  _TouchUpPainter({
    required this.eraseColor,
    required this.restoreColor,
    required this.image,
    required this.stroke,
    required this.strokeWidth,
    required this.erase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (stroke.isEmpty) return;
    final paint = Paint()
      ..color = (erase ? eraseColor : restoreColor).withAlpha(120)
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (stroke.length == 1) {
      canvas.drawCircle(
          stroke.first, strokeWidth / 2, paint..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
    for (final p in stroke.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TouchUpPainter old) =>
      old.image != image ||
      old.stroke.length != stroke.length ||
      old.erase != erase ||
      old.strokeWidth != strokeWidth;
}

Color colorSchemeScrim(BuildContext context) =>
    Theme.of(context).colorScheme.scrim.withValues(alpha: 0.38);
