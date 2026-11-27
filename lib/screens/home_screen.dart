import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_info.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/admob_service.dart';
import '../services/photo_picker.dart';
import '../services/project_store.dart';

/// Home: the privacy promise and one obvious way to start.
class HomeScreen extends StatefulWidget {
  final PhotoPicker picker;
  final ProjectStore? store;
  final Widget banner;

  const HomeScreen({
    super.key,
    this.picker = const PhotoPicker(),
    this.store,
    this.banner = const BannerAdWidget(),
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  ProjectStore get _store => widget.store ?? ProjectStore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recoverLostPhoto();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recoverLostPhoto();
  }

  Future<void> _recoverLostPhoto() async {
    final f = await widget.picker.retrieveLostPhoto();
    if (f != null) _open([f]);
  }

  void _open(List<File> files) {
    if (files.isEmpty || !mounted) return;
    if (files.length == 1) {
      context.push(RouteNames.processing, extra: files.first);
    } else {
      context.push(RouteNames.batch, extra: files);
    }
  }

  Future<void> _pick(ImageSource source) async {
    final f = await widget.picker.pickPhoto(source);
    if (f != null) _open([f]);
  }

  Future<void> _pickSeveral() async => _open(await widget.picker.pickPhotos());

  Future<void> _openEraser() async {
    final f = await widget.picker.pickPhoto(ImageSource.gallery);
    if (f != null && mounted) context.push(RouteNames.eraser, extra: f);
  }

  void _showTips() {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.tipsTitle, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              for (final (icon, tip) in [
                (Icons.contrast, l.tip1),
                (Icons.pets_outlined, l.tip2),
                (Icons.brush_outlined, l.tip3),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(child: Text(tip)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.auto_fix_high,
                          color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(kAppName,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                  const SizedBox(height: 28),
                  Text(l.headline, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Row(children: [
                    Icon(Icons.lock_outline, size: 18, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l.privacyLine,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                  ]),
                  const SizedBox(height: 28),
                  SizedBox(
                    height: 64,
                    child: FilledButton.icon(
                      onPressed: () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(l.choosePhoto),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(l.camera),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickSeveral,
                        icon: const Icon(Icons.collections_outlined),
                        label: Text(l.several),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(Icons.auto_fix_high, color: scheme.primary),
                      title: Text(l.eraserTitle),
                      subtitle: Text(l.eraserCardSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openEraser,
                    ),
                  ),
                  ValueListenableBuilder<List<Project>>(
                    valueListenable: _store.projects,
                    builder: (context, projects, _) => projects.isEmpty
                        ? const SizedBox.shrink()
                        : _RecentRow(projects: projects.take(8).toList()),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _showTips,
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(l.betterResults),
                    ),
                  ),
                ],
              ),
            ),
            widget.banner,
          ],
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  final List<Project> projects;
  const _RecentRow({required this.projects});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(l.recent, style: theme.textTheme.titleMedium)),
            TextButton(
              onPressed: () => context.go(RouteNames.projects),
              child: Text(l.seeAll),
            ),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: projects.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final p = projects[i];
                return Semantics(
                  button: true,
                  label: l.openProject,
                  child: InkWell(
                    key: ValueKey('recent-${p.id}'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push(RouteNames.editorFor(p.id)),
                    child: Ink(
                      width: 88,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Image.file(File(p.cutoutPath),
                            cacheWidth: 200,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.image_outlined)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
