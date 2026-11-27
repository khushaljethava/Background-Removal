import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:path_provider/path_provider.dart';
import '../core/app_info.dart';
import '../core/constants/app_constants.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/app_state_service.dart';
import '../services/image_processing_service.dart';
import '../services/project_store.dart';

/// Removes the background of one photo, saves it as a project, then opens
/// the editor.
typedef RemoveBg = Future<Uint8List> Function(File file,
    {required int maxDimension});

Future<Uint8List> _defaultRemoveBg(File f, {required int maxDimension}) =>
    ImageProcessingService.removeBackground(f, maxDimension: maxDimension);

/// Smaller retry size offered when a photo fails (usually memory).
const int kSmallerRetryDimension = 2048;

enum _Phase { working, noSubject, failed }

class ProcessingScreen extends StatefulWidget {
  final File imageFile;
  final RemoveBg removeBg;
  final ProjectStore? store;

  const ProcessingScreen({
    super.key,
    required this.imageFile,
    RemoveBg? removeBg,
    this.store,
  }) : removeBg = removeBg ?? _defaultRemoveBg;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);
  _Phase _phase = _Phase.working;
  bool _cancelled = false;

  ProjectStore get _store => widget.store ?? ProjectStore.instance;

  @override
  void initState() {
    super.initState();
    _run(AppConstants.maxOutputDimension);
  }

  @override
  void dispose() {
    _cancelled = true;
    _scan.dispose();
    super.dispose();
  }

  Future<void> _run(int maxDimension) async {
    setState(() => _phase = _Phase.working);
    try {
      final png =
          await widget.removeBg(widget.imageFile, maxDimension: maxDimension);
      if (_cancelled) return;
      final project =
          await _store.add(original: widget.imageFile, cutoutPng: png);
      if (_cancelled) return;
      await _afterSuccess(project);
      if (!mounted || _cancelled) return;
      HapticFeedback.mediumImpact();
      context.pushReplacement(RouteNames.editorFor(project.id));
    } on NoSubjectException {
      if (mounted && !_cancelled) setState(() => _phase = _Phase.noSubject);
    } catch (e) {
      debugPrint('Background removal failed: $e');
      if (mounted && !_cancelled) setState(() => _phase = _Phase.failed);
    }
  }

  /// Auto-save (if on) and the one-time review prompt.
  Future<void> _afterSuccess(Project project) async {
    final appState = AppStateService();
    await appState.incrementProcessCount();
    if (appState.autoSaveToGallery) {
      try {
        final dir = await getTemporaryDirectory();
        final f = await File(project.cutoutPath)
            .copy('${dir.path}/bg_removed_${project.id}.png');
        await Gal.putImage(f.path, album: kAppName);
        await f.delete();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(AppLocalizations.of(context).autoSaveFailed)));
        }
      }
    }
    if (appState.shouldPromptReview) {
      await appState.setReviewPrompted();
      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        Future.delayed(const Duration(seconds: 2), review.requestReview);
      }
    }
  }

  void _cancel() {
    _cancelled = true;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(onPressed: _cancel, child: Text(l.cancel)),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            _Preview(
                file: widget.imageFile,
                scan: _scan,
                active: _phase == _Phase.working),
            const SizedBox(height: 28),
            ...switch (_phase) {
              _Phase.working => [
                  Text(l.removingBackground,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.lock_outline, size: 18, color: scheme.primary),
                    const SizedBox(width: 8),
                    Text(l.happeningOnPhone,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
                ],
              _Phase.noSubject => _message(
                  theme,
                  icon: Icons.person_search_outlined,
                  title: l.noSubjectTitle,
                  body: l.noSubjectBody,
                  actions: [
                    FilledButton(
                        onPressed: () => context.pop(),
                        child: Text(l.tryAnotherPhoto)),
                  ],
                ),
              _Phase.failed => _message(
                  theme,
                  icon: Icons.error_outline,
                  title: l.errorTitle,
                  body: l.errorBody,
                  actions: [
                    FilledButton(
                        onPressed: () => _run(kSmallerRetryDimension),
                        child: Text(l.trySmaller)),
                    const SizedBox(height: 8),
                    OutlinedButton(
                        onPressed: () => _run(AppConstants.maxOutputDimension),
                        child: Text(l.tryAgain)),
                  ],
                ),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _message(ThemeData theme,
          {required IconData icon,
          required String title,
          required String body,
          required List<Widget> actions}) =>
      [
        Icon(icon, size: 40, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(title,
            textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        ...actions,
      ];
}

/// The photo with a soft light sweeping over it while working.
class _Preview extends StatelessWidget {
  final File file;
  final Animation<double> scan;
  final bool active;
  const _Preview(
      {required this.file, required this.scan, required this.active});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Square, but never taller than half the screen so the status stays
    // visible on tablets and in landscape.
    final maxH = MediaQuery.sizeOf(context).height * 0.45;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH, maxWidth: maxH),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(color: scheme.surfaceContainerHighest),
              Image.file(file,
                  fit: BoxFit.contain,
                  cacheWidth: 900,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              if (active)
                AnimatedBuilder(
                  animation: scan,
                  builder: (context, _) => Align(
                    alignment: Alignment(0, scan.value * 2 - 1),
                    child: Container(
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            scheme.primary.withValues(alpha: 0),
                            scheme.primary.withValues(alpha: 0.35),
                            scheme.primary.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
