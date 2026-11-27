import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../core/constants/app_constants.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/admob_service.dart';
import '../services/app_state_service.dart';
import '../services/image_processing_service.dart';
import '../services/project_store.dart';
import 'editor_screen.dart';
import 'processing_screen.dart';

enum _St { waiting, working, done, noSubject, failed, skipped }

class _Item {
  final File file;
  _St state = _St.waiting;
  Project? project;
  _Item(this.file);
}

/// Several photos: processes them one by one, shows a grid to review, then
/// Save all / Share all. Each finished photo is a project.
class BatchScreen extends StatefulWidget {
  final List<File> files;
  final RemoveBg? removeBg;
  final EditorIo io;
  final ProjectStore? store;

  const BatchScreen({
    super.key,
    required this.files,
    this.removeBg,
    this.io = const EditorIo(),
    this.store,
  });

  @override
  State<BatchScreen> createState() => _BatchScreenState();
}

class _BatchScreenState extends State<BatchScreen> {
  late final List<_Item> _items = [for (final f in widget.files) _Item(f)];
  bool _running = true;
  bool _stopRequested = false;
  bool _autoSaved = false;
  bool _busy = false;

  ProjectStore get _store => widget.store ?? ProjectStore.instance;
  Iterable<_Item> get _done => _items.where((i) => i.state == _St.done);

  @override
  void initState() {
    super.initState();
    _autoSaved = AppStateService().autoSaveToGallery;
    _process();
  }

  @override
  void dispose() {
    _stopRequested = true;
    _wakelock(false);
    super.dispose();
  }

  // Not available in tests or on every device; never worth failing over.
  void _wakelock(bool on) {
    try {
      (on ? WakelockPlus.enable() : WakelockPlus.disable())
          .catchError((Object _) {});
    } catch (_) {}
  }

  Future<void> _process() async {
    _wakelock(true);
    final removeBg = widget.removeBg ??
        (File f, {required int maxDimension}) =>
            ImageProcessingService.removeBackground(f,
                maxDimension: maxDimension);
    for (final item in _items) {
      if (_stopRequested) {
        item.state = _St.skipped;
        continue;
      }
      setState(() => item.state = _St.working);
      try {
        final png = await removeBg(item.file,
            maxDimension: AppConstants.maxOutputDimension);
        item.project = await _store.add(original: item.file, cutoutPng: png);
        if (_autoSaved) await _saveOne(item.project!);
        item.state = _St.done;
      } on NoSubjectException {
        item.state = _St.noSubject;
      } catch (e) {
        debugPrint('Batch item failed: $e');
        item.state = _St.failed;
      }
      await AppStateService().incrementProcessCount();
      if (!mounted) return;
      setState(() {});
    }
    _wakelock(false);
    if (mounted) setState(() => _running = false);
  }

  /// Every cut-out file is called cutout*.png; gallery and share targets
  /// need distinct names, so hand out named copies.
  Future<File> _namedCopy(Project p) => File(p.cutoutPath)
      .copy('${Directory.systemTemp.path}/bg_removed_${p.id}.png');

  Future<void> _saveOne(Project p) async =>
      widget.io.saveToGallery((await _namedCopy(p)).path);

  Future<void> _saveAll() async {
    setState(() => _busy = true);
    try {
      for (final item in _done) {
        await _saveOne(item.project!);
      }
      _autoSaved = true;
      await AdMobService().afterSuccessfulSave();
    } catch (e) {
      debugPrint('Save all failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context).saveFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareAll() async {
    setState(() => _busy = true);
    try {
      final files = [
        for (final i in _done) XFile((await _namedCopy(i.project!)).path)
      ];
      await widget.io.share(files);
      await AdMobService().afterSuccessfulSave();
    } catch (e) {
      debugPrint('Share all failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final finished = _items
        .where((i) => i.state != _St.waiting && i.state != _St.working)
        .length;
    final hasDone = _done.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.batchTitle(_items.length)),
        actions: [
          if (_running)
            TextButton(
              onPressed: _stopRequested
                  ? null
                  : () => setState(() => _stopRequested = true),
              child: Text(l.stop),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(children: [
              LinearProgressIndicator(
                value: _items.isEmpty ? 1 : finished / _items.length,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 8),
              Text(
                _running
                    ? l.batchProgress(finished, _items.length)
                    : (_stopRequested && finished < _items.length
                        ? l.stopped
                        : l.tapToEdit),
                style: theme.textTheme.bodyMedium,
              ),
            ]),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12),
              itemCount: _items.length,
              itemBuilder: (context, i) => _Tile(item: _items[i]),
            ),
          ),
          if (!_running)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: hasDone && !_busy ? _shareAll : null,
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l.shareAll),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _autoSaved
                      ? FilledButton.tonalIcon(
                          onPressed: null,
                          icon: const Icon(Icons.check),
                          label: Text(l.saved))
                      : FilledButton.icon(
                          onPressed: hasDone && !_busy ? _saveAll : null,
                          icon: const Icon(Icons.download),
                          label: Text(l.saveAll)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final _Item item;
  const _Tile({required this.item});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final p = item.project;
    final (IconData? icon, String? label) = switch (item.state) {
      _St.noSubject => (Icons.person_search_outlined, l.noClearSubject),
      _St.failed => (Icons.error_outline, l.didntWork),
      _St.skipped => (Icons.block, l.stopped),
      _ => (null, null),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: p == null ? null : () => context.push(RouteNames.editorFor(p.id)),
      child: Ink(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(fit: StackFit.expand, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(File(p?.cutoutPath ?? item.file.path),
                fit: BoxFit.contain,
                cacheWidth: 320,
                opacity: AlwaysStoppedAnimation(p == null ? 0.5 : 1),
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
          if (item.state == _St.working)
            const Center(child: CircularProgressIndicator()),
          if (item.state == _St.done)
            Positioned(
              right: 6,
              top: 6,
              child: Icon(Icons.check_circle, color: scheme.primary),
            ),
          if (label != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, color: scheme.error),
                  Text(label, textAlign: TextAlign.center),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
