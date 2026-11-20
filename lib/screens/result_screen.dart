import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:super_clipboard/super_clipboard.dart';
import '../core/constants/app_constants.dart';
import '../core/routing/app_router.dart';
import '../core/routing/route_names.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../services/admob_service.dart';
import '../services/app_state_service.dart';
import '../services/image_processing_service.dart';
import '../widgets/background_picker.dart';
import '../widgets/checkerboard_painter.dart';
import '../widgets/image_compare_slider.dart';
import '../widgets/toggle_tab.dart';
import 'refine_screen.dart';

/// Result screen: live composition editor (background, shadow, outline,
/// move/scale subject), before/after slider, refine brush and export.
///
/// Export renders the on-screen composition at full resolution
/// (WYSIWYG), so preview and saved file always match.
class ResultScreen extends StatefulWidget {
  final File originalFile;
  final Uint8List resultPngBytes;
  final int processingTimeMs;

  const ResultScreen({
    super.key,
    required this.originalFile,
    required this.resultPngBytes,
    this.processingTimeMs = 0,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

/// Everything the user can change; snapshotted for undo.
class _EditState {
  final Uint8List fg;
  final String bg;
  final Color color;
  final Uint8List? bgImage;
  final bool shadow;
  final bool outline;
  final double scale;
  final Offset offset; // fraction of canvas size

  const _EditState({
    required this.fg,
    this.bg = 'transparent',
    this.color = Colors.blue,
    this.bgImage,
    this.shadow = false,
    this.outline = false,
    this.scale = 1,
    this.offset = Offset.zero,
  });

  _EditState copyWith({
    Uint8List? fg,
    String? bg,
    Color? color,
    Uint8List? bgImage,
    bool? shadow,
    bool? outline,
    double? scale,
    Offset? offset,
  }) =>
      _EditState(
        fg: fg ?? this.fg,
        bg: bg ?? this.bg,
        color: color ?? this.color,
        bgImage: bgImage ?? this.bgImage,
        shadow: shadow ?? this.shadow,
        outline: outline ?? this.outline,
        scale: scale ?? this.scale,
        offset: offset ?? this.offset,
      );

  bool get isTransformed => scale != 1 || offset != Offset.zero;

  /// Raw model PNG can be exported as-is (no rendering needed).
  bool get isPlain => bg == 'transparent' && !shadow && !outline && !isTransformed;
}

class _ResultScreenState extends State<ResultScreen>
    with SingleTickerProviderStateMixin {
  late _EditState _s = _EditState(fg: widget.resultPngBytes);
  final List<_EditState> _undoStack = [];
  static const int _maxUndo = 20;

  Size? _fgSize; // pixel size of _s.fg
  bool _compare = false;
  String? _busyLabel; // non-null → export in progress overlay

  final GlobalKey _exportKey = GlobalKey();
  late final AnimationController _entryController;
  late final Animation<double> _entryAnimation;

  // Gesture baseline for move/scale.
  double _gestureStartScale = 1;
  Offset _gestureStartOffset = Offset.zero;
  Offset _gestureStartFocal = Offset.zero;

  bool get _hasOriginal => !kIsWeb && widget.originalFile.existsSync();

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: AppConstants.longAnimationMs),
    );
    _entryAnimation =
        CurvedAnimation(parent: _entryController, curve: Curves.easeOutBack);
    // Fresh result → "pop-in" celebration; reopened from history → instant.
    if (widget.processingTimeMs > 0) {
      _entryController.forward();
    } else {
      _entryController.value = 1;
    }
    _measureFg();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  Future<void> _measureFg() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(_s.fg);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final size = Size(desc.width.toDouble(), desc.height.toDouble());
    desc.dispose();
    buffer.dispose();
    if (mounted) setState(() => _fgSize = size);
  }

  // --- Edit state / undo ----------------------------------------------------

  void _apply(_EditState next) {
    if (_undoStack.length >= _maxUndo) _undoStack.removeAt(0);
    _undoStack.add(_s);
    final fgChanged = !identical(next.fg, _s.fg);
    setState(() => _s = next);
    if (fgChanged) _measureFg();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    final fgChanged = !identical(prev.fg, _s.fg);
    setState(() => _s = prev);
    if (fgChanged) _measureFg();
    HapticFeedback.lightImpact();
  }

  // --- Export ---------------------------------------------------------------

  /// Runs [task] with a blocking progress overlay; shows errors as snackbars.
  Future<void> _busy(String label, Future<void> Function() task) async {
    if (_busyLabel != null) return;
    setState(() => _busyLabel = label);
    try {
      await task();
    } catch (e) {
      _snack('Failed: $e', icon: Icons.error_outline);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }

  /// Final bytes of the current composition (PNG, or JPEG on white).
  Future<Uint8List> _render({bool asJpeg = false}) async {
    if (_s.isPlain && !asJpeg) return _s.fg;

    if (_compare) {
      setState(() => _compare = false);
      await WidgetsBinding.instance.endOfFrame;
    }
    // Let freshly selected background images finish decoding.
    await WidgetsBinding.instance.endOfFrame;

    final boundary = _exportKey.currentContext!.findRenderObject()
        as RenderRepaintBoundary;
    final ratio = _fgSize!.width / boundary.size.width;
    final image = await boundary.toImage(pixelRatio: ratio);
    final data =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    final w = image.width, h = image.height;
    image.dispose();
    final rgba = data!.buffer.asUint8List();
    return asJpeg
        ? ImageProcessingService.rgbaToJpeg(rgba, w, h,
            quality: AppStateService().jpegQuality)
        : ImageProcessingService.rgbaToPng(rgba, w, h);
  }

  Future<File> _tempFile(Uint8List bytes, String ext) async {
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/bg_removed_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await file.writeAsBytes(bytes);
    return file;
  }

  Future<void> _save({required bool asJpeg}) => _busy('Saving…', () async {
        final bytes = await _render(asJpeg: asJpeg);
        final file = await _tempFile(bytes, asJpeg ? 'jpg' : 'png');
        await Gal.putImage(file.path, album: 'BG Remover');
        HapticFeedback.mediumImpact();
        _snack(asJpeg ? 'Saved as JPEG to Photos' : 'Saved to Photos');
      });

  Future<void> _share() => _busy('Preparing…', () async {
        final file = await _tempFile(await _render(), 'png');
        await Share.shareXFiles([XFile(file.path)],
            text: 'Background removed with AI Background Remover');
      });

  Future<void> _copy() => _busy('Copying…', () async {
        final bytes = await _render();
        final clipboard = SystemClipboard.instance;
        if (clipboard == null) {
          // Platform without clipboard image support → share sheet instead.
          final file = await _tempFile(bytes, 'png');
          await Share.shareXFiles([XFile(file.path)]);
          return;
        }
        final item = DataWriterItem()..add(Formats.png(bytes));
        await clipboard.write([item]);
        HapticFeedback.lightImpact();
        _snack('Copied — paste it into any app');
      });

  Future<void> _exportPreset(ExportPreset preset) =>
      _busy('Exporting ${preset.label}…', () async {
        final bytes = await ImageProcessingService.fitToCanvas(_s.fg, preset);
        final file =
            await _tempFile(bytes, preset.whiteBackground ? 'jpg' : 'png');
        await Gal.putImage(file.path, album: 'BG Remover');
        HapticFeedback.mediumImpact();
        _snack('${preset.label} saved to Photos');
      });

  void _snack(String text, {IconData icon = Icons.check_circle}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(icon,
            color: icon == Icons.check_circle ? AppColors.success : null,
            size: 20),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text)),
      ]),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
    ));
  }

  // --- Editing actions ------------------------------------------------------

  Future<void> _crop() => _busy('Cropping…', () async {
        final cropped = await ImageProcessingService.cropToSubject(_s.fg);
        _apply(_s.copyWith(fg: cropped, scale: 1, offset: Offset.zero));
        HapticFeedback.lightImpact();
      });

  Future<void> _refine() async {
    final edited = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => RefineScreen(pngBytes: _s.fg)),
    );
    if (edited != null && mounted) _apply(_s.copyWith(fg: edited));
  }

  Future<void> _pickBackgroundImage() async {
    final xFile = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (xFile == null) return;
    final bytes = await xFile.readAsBytes();
    if (mounted) _apply(_s.copyWith(bg: 'image', bgImage: bytes));
  }

  /// "New image": straight to the gallery, then process — no Home detour.
  Future<void> _processNext() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: AppConstants.maxImageDimension.toDouble(),
      maxHeight: AppConstants.maxImageDimension.toDouble(),
      imageQuality: AppConstants.imageQuality,
    );
    if (x != null && mounted) {
      context.pushReplacement(RouteNames.processing, extra: File(x.path));
    }
  }

  /// HD re-process: free for Pro, otherwise behind a rewarded ad.
  Future<void> _reprocessHd() async {
    if (!AppStateService().isPro) {
      final earned = await AdMobService().showRewardedAd();
      if (!earned) return;
    }
    if (!mounted) return;
    context.pushReplacement(
      RouteNames.processing,
      extra: ProcessingArgs(widget.originalFile,
          maxDimension: AppConstants.maxImageDimension),
    );
  }

  // --- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final rs = ResponsiveSize.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () {
            HapticFeedback.lightImpact();
            context.pop();
          },
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text('Result', style: theme.textTheme.titleLarge),
        centerTitle: true,
        actions: [
          if (_undoStack.isNotEmpty)
            IconButton(
              tooltip: 'Undo',
              onPressed: _busyLabel == null ? _undo : null,
              icon: const Icon(Icons.undo),
            ),
          if (widget.processingTimeMs > 0)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: Center(
                child: Text(
                  '${(widget.processingTimeMs / 1000).toStringAsFixed(1)}s',
                  semanticsLabel:
                      'Processed in ${(widget.processingTimeMs / 1000).toStringAsFixed(1)} seconds',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFamily: 'JetBrains Mono',
                    color: AppColors.tertiaryContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.sm),
            if (_hasOriginal) _buildViewToggle(),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: Padding(
                padding: rs.horizontalPadding,
                child: ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.0).animate(_entryAnimation),
                  child: FadeTransition(
                    opacity: _entryController,
                    child: _buildPreview(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildEditRow(colorScheme),
            const SizedBox(height: AppSpacing.sm),
            _buildExportButtons(colorScheme),
            const SizedBox(height: AppSpacing.sm),
            _buildFooter(),
            const SizedBox(height: AppSpacing.xs),
            const BannerAdWidget(),
            const SizedBox(height: AppSpacing.xs),
          ],
        ),
      ),
    );
  }

  Widget _buildViewToggle() {
    return Container(
      margin: AppSpacing.paddingHorizontalXl,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: AppSpacing.borderRadiusLg,
      ),
      child: Row(children: [
        Expanded(
          child: ToggleTab(
            label: 'Result',
            icon: Icons.auto_fix_high,
            isSelected: !_compare,
            onTap: () => setState(() => _compare = false),
          ),
        ),
        Expanded(
          child: ToggleTab(
            label: 'Compare',
            icon: Icons.compare,
            isSelected: _compare,
            onTap: () => setState(() => _compare = true),
          ),
        ),
      ]),
    );
  }

  Widget _buildPreview() {
    final fgSize = _fgSize;
    if (fgSize == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final Widget content;
    if (_compare) {
      content = Stack(fit: StackFit.expand, children: [
        const CheckerboardBackground(),
        ImageCompareSlider(
          beforeImage: widget.originalFile,
          afterImageBytes: _s.fg,
        ),
      ]);
    } else {
      content = Center(
        child: AspectRatio(
          aspectRatio: fgSize.width / fgSize.height,
          child: ClipRRect(
            borderRadius: AppSpacing.borderRadiusXl,
            child: Stack(fit: StackFit.expand, children: [
              // Outside the boundary: never exported.
              if (_s.bg == 'transparent') const CheckerboardBackground(),
              GestureDetector(
                onScaleStart: (d) {
                  _gestureStartScale = _s.scale;
                  _gestureStartOffset = _s.offset;
                  _gestureStartFocal = d.localFocalPoint;
                  _apply(_s); // undo point before the gesture
                },
                onScaleUpdate: (d) {
                  final box =
                      _exportKey.currentContext?.size ?? const Size(1, 1);
                  final delta = d.localFocalPoint - _gestureStartFocal;
                  setState(() => _s = _s.copyWith(
                        scale: (_gestureStartScale * d.scale).clamp(0.2, 4.0),
                        offset: _gestureStartOffset +
                            Offset(delta.dx / box.width, delta.dy / box.height),
                      ));
                },
                onDoubleTap: _s.isTransformed
                    ? () => _apply(_s.copyWith(scale: 1, offset: Offset.zero))
                    : null,
                child: RepaintBoundary(
                  key: _exportKey,
                  child: _Composition(
                    state: _s,
                    originalFile: _hasOriginal ? widget.originalFile : null,
                    targetWidth: fgSize.width.round(),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
    }

    return Stack(fit: StackFit.expand, children: [
      ClipRRect(borderRadius: AppSpacing.borderRadiusXl, child: content),
      if (!_compare && _s.isTransformed)
        Positioned(
          right: 8,
          top: 8,
          child: ActionChip(
            avatar: const Icon(Icons.center_focus_strong, size: 16),
            label: const Text('Reset'),
            onPressed: () =>
                _apply(_s.copyWith(scale: 1, offset: Offset.zero)),
          ),
        ),
      if (_busyLabel != null)
        Positioned.fill(
          child: ClipRRect(
            borderRadius: AppSpacing.borderRadiusXl,
            child: ColoredBox(
              color: Colors.black54,
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: AppSpacing.md),
                  Text(_busyLabel!,
                      style: const TextStyle(color: Colors.white)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  /// Background / shadow / outline / crop / refine / sizes.
  Widget _buildEditRow(ColorScheme colorScheme) {
    final enabled = _busyLabel == null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: ResponsiveSize.of(context).horizontalPadding,
      child: Row(children: [
        _ToolChip(
          icon: Icons.format_color_fill,
          label: 'Background',
          onTap: enabled ? _showBackgroundPicker : null,
        ),
        _ToolChip(
          icon: Icons.brush,
          label: 'Refine',
          onTap: enabled ? _refine : null,
        ),
        _ToolChip(
          icon: Icons.crop,
          label: 'Crop',
          onTap: enabled ? _crop : null,
        ),
        _ToolChip(
          icon: Icons.blur_on,
          label: 'Shadow',
          selected: _s.shadow,
          onTap: enabled
              ? () => _apply(_s.copyWith(shadow: !_s.shadow))
              : null,
        ),
        _ToolChip(
          icon: Icons.border_outer,
          label: 'Outline',
          selected: _s.outline,
          onTap: enabled
              ? () => _apply(_s.copyWith(outline: !_s.outline))
              : null,
        ),
        _ToolChip(
          icon: Icons.aspect_ratio,
          label: 'Sizes',
          onTap: enabled ? _showPresets : null,
        ),
      ]),
    );
  }

  Widget _buildExportButtons(ColorScheme colorScheme) {
    final rs = ResponsiveSize.of(context);
    final enabled = _busyLabel == null;
    final preferJpeg = AppStateService().exportFormat == 'JPEG';
    return Padding(
      padding: rs.horizontalPadding,
      child: Row(children: [
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            onPressed: enabled ? () => _save(asJpeg: preferJpeg) : null,
            icon: const Icon(Icons.download, size: 20),
            label: Text(preferJpeg ? 'SAVE JPG' : 'SAVE PNG'),
            style: FilledButton.styleFrom(padding: rs.buttonPaddingCompact),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        _CircleAction(
          icon: Icons.image,
          label: preferJpeg ? 'PNG' : 'JPEG',
          tooltip: preferJpeg ? 'Save as PNG' : 'Save as JPEG',
          onTap: enabled ? () => _save(asJpeg: !preferJpeg) : null,
        ),
        _CircleAction(
          icon: Icons.copy,
          label: 'Copy',
          tooltip: 'Copy image to clipboard',
          onTap: enabled ? _copy : null,
        ),
        _CircleAction(
          icon: Icons.share,
          label: 'Share',
          tooltip: 'Share image',
          onTap: enabled ? _share : null,
        ),
      ]),
    );
  }

  Widget _buildFooter() {
    final rs = ResponsiveSize.of(context);
    final canHd = _hasOriginal &&
        (AppStateService().isPro || AdMobService().isRewardedReady);
    return Padding(
      padding: rs.horizontalPadding,
      child: Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _processNext,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: const Text('NEXT IMAGE'),
            style: OutlinedButton.styleFrom(padding: rs.buttonPaddingCompact),
          ),
        ),
        if (canHd) ...[
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _reprocessHd,
              icon: Icon(
                  AppStateService().isPro
                      ? Icons.hd
                      : Icons.play_circle_outline,
                  size: 18),
              label: Text(AppStateService().isPro ? 'REDO IN HD' : 'AD → HD'),
              style:
                  OutlinedButton.styleFrom(padding: rs.buttonPaddingCompact),
            ),
          ),
        ],
      ]),
    );
  }

  // --- Sheets -----------------------------------------------------------------

  void _showBackgroundPicker() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => BackgroundPicker(
        selectedBackground: _s.bg,
        onBackgroundSelected: (bg) {
          Navigator.pop(sheetContext);
          if (bg == 'image') {
            _pickBackgroundImage();
          } else if (bg == 'custom') {
            _showColorPicker();
          } else if (bg != _s.bg) {
            _apply(_s.copyWith(bg: bg));
          }
        },
      ),
    );
  }

  void _showColorPicker() {
    const colors = [
      Colors.red, Colors.pink, Colors.purple, Colors.deepPurple,
      Colors.indigo, Colors.blue, Colors.lightBlue, Colors.cyan,
      Colors.teal, Colors.green, Colors.lightGreen, Colors.lime,
      Colors.yellow, Colors.amber, Colors.orange, Colors.deepOrange,
      Colors.brown, Colors.grey, Colors.blueGrey,
    ];
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('PICK A COLOR'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final color in colors)
                Semantics(
                  button: true,
                  label: 'Color',
                  child: GestureDetector(
                    onTap: () {
                      Navigator.pop(dialogContext);
                      _apply(_s.copyWith(bg: 'custom', color: color));
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: AppSpacing.borderRadiusSm,
                        border: Border.all(
                          color: _s.color == color
                              ? Colors.white
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  void _showPresets() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text('Export for…',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          for (final preset in ExportPreset.all)
            ListTile(
              leading: const Icon(Icons.photo_size_select_large),
              title: Text(preset.label),
              subtitle: Text(preset.description),
              onTap: () {
                Navigator.pop(sheetContext);
                _exportPreset(preset);
              },
            ),
          const SizedBox(height: AppSpacing.sm),
        ]),
      ),
    );
  }
}

/// The exported composition: background + (shadow, outline) + subject.
/// Lives inside the RepaintBoundary that [_ResultScreenState._render] captures.
class _Composition extends StatelessWidget {
  final _EditState state;
  final File? originalFile;
  final int targetWidth; // decode size for background photos

  const _Composition({
    required this.state,
    required this.originalFile,
    required this.targetWidth,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      final fg = MemoryImage(state.fg);
      Widget subject(Widget Function(Widget) wrap) => wrap(Image(
            image: fg,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            filterQuality: FilterQuality.high,
          ));

      final outlineR = (size.width * 0.008).clamp(1.5, 8.0);
      return Stack(fit: StackFit.expand, children: [
        _background(size),
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(
              state.offset.dx * size.width, state.offset.dy * size.height, 0)
            ..scaleByDouble(state.scale, state.scale, 1, 1),
          child: Stack(fit: StackFit.expand, children: [
            if (state.shadow)
              subject((child) => Transform.translate(
                    offset: Offset(size.width * 0.015, size.height * 0.02),
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                          sigmaX: size.width * 0.02,
                          sigmaY: size.width * 0.02),
                      child: ColorFiltered(
                        colorFilter: const ColorFilter.mode(
                            Colors.black54, BlendMode.srcIn),
                        child: child,
                      ),
                    ),
                  )),
            if (state.outline)
              // ponytail: 12 offset copies ≈ dilation; real morphology if
              // thick outlines are ever needed.
              for (int i = 0; i < 12; i++)
                subject((child) => Transform.translate(
                      offset: Offset.fromDirection(i * 3.14159 / 6, outlineR),
                      child: ColorFiltered(
                        colorFilter: const ColorFilter.mode(
                            Colors.white, BlendMode.srcIn),
                        child: child,
                      ),
                    )),
            subject((child) => child),
          ]),
        ),
      ]);
    });
  }

  Widget _background(Size size) {
    final bg = state.bg;
    if (bg.startsWith('gradient:')) {
      final i = int.tryParse(bg.substring(9)) ?? 0;
      return DecoratedBox(
          decoration: BoxDecoration(
              gradient: kBackgroundGradients[
                      i.clamp(0, kBackgroundGradients.length - 1)]
                  .$2));
    }
    switch (bg) {
      case 'white':
        return const ColoredBox(color: Colors.white);
      case 'black':
        return const ColoredBox(color: Colors.black);
      case 'custom':
        return ColoredBox(color: state.color);
      case 'blur':
        if (originalFile == null) return const ColoredBox(color: Colors.grey);
        return ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
                sigmaX: size.width * 0.04,
                sigmaY: size.width * 0.04,
                tileMode: TileMode.clamp),
            child: Image.file(originalFile!,
                fit: BoxFit.cover, cacheWidth: targetWidth),
          ),
        );
      case 'image':
        final bytes = state.bgImage;
        if (bytes == null) return const ColoredBox(color: Colors.grey);
        return Image.memory(bytes,
            fit: BoxFit.cover, cacheWidth: targetWidth, gaplessPlayback: true);
      case 'transparent':
      default:
        return const SizedBox.shrink();
    }
  }
}

/// Toggleable tool chip in the edit row.
class _ToolChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _ToolChip({
    required this.icon,
    required this.label,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: FilterChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: onTap == null ? null : (_) => onTap!(),
      ),
    );
  }
}

/// Circular icon button with label, used in the export row.
class _CircleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;

  const _CircleAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icon, size: 20),
          style: IconButton.styleFrom(
            backgroundColor: colorScheme.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
              side: BorderSide(
                color: AppColors.outlineVariant.withAlpha(50),
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurface.withAlpha(150),
            ),
          ),
        ),
      ]),
    );
  }
}
