import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/project_store.dart';
import '../widgets/checkerboard_painter.dart';

/// Saved cut-outs, newest first. Tap to keep editing; long-press to select.
class ProjectsScreen extends StatefulWidget {
  final ProjectStore? store;
  const ProjectsScreen({super.key, this.store});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  ProjectStore get _store => widget.store ?? ProjectStore.instance;
  bool _favouritesOnly = false;
  final Set<String> _selected = {};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(String id) => setState(
      () => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  Future<void> _confirmDelete(List<String> ids) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.deleteProjectsTitle(ids.length)),
        content: Text(l.deleteProjectBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: Text(l.delete)),
        ],
      ),
    );
    if (ok != true) return;
    await _store.delete(ids);
    if (mounted) setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ValueListenableBuilder<List<Project>>(
      valueListenable: _store.projects,
      builder: (context, all, _) {
        final shown =
            _favouritesOnly ? all.where((p) => p.favorite).toList() : all;
        return Scaffold(
          appBar: AppBar(
            leading: _selecting
                ? IconButton(
                    tooltip: l.clearSelection,
                    onPressed: () => setState(_selected.clear),
                    icon: const Icon(Icons.close))
                : null,
            title: Text(
                _selecting ? l.selectedCount(_selected.length) : l.navProjects),
            actions: [
              if (_selecting)
                TextButton(
                  onPressed: () => _confirmDelete(_selected.toList()),
                  child: Text(l.deleteCount(_selected.length)),
                )
              else if (all.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: l.more,
                  onSelected: (_) =>
                      _confirmDelete([for (final p in all) p.id]),
                  itemBuilder: (_) =>
                      [PopupMenuItem(value: 'all', child: Text(l.deleteAll))],
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l.filterAll)),
                  ButtonSegment(value: true, label: Text(l.filterFavourites)),
                ],
                selected: {_favouritesOnly},
                onSelectionChanged: (s) =>
                    setState(() => _favouritesOnly = s.first),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? _Empty(
                      text: _favouritesOnly ? l.noFavourites : l.noProjects,
                      icon: _favouritesOnly
                          ? Icons.star_border
                          : Icons.photo_library_outlined)
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 180,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final p = shown[i];
                        return _Tile(
                          project: p,
                          selected: _selected.contains(p.id),
                          onTap: _selecting
                              ? () => _toggle(p.id)
                              : () => context.push(RouteNames.editorFor(p.id)),
                          onLongPress: () => _toggle(p.id),
                          onFavourite: () =>
                              _store.setFavorite(p.id, !p.favorite),
                        );
                      },
                    ),
            ),
          ]),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  final Project project;
  final bool selected;
  final VoidCallback onTap, onLongPress, onFavourite;

  const _Tile({
    required this.project,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onFavourite,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('project-${project.id}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(fit: StackFit.expand, children: [
          const CheckerboardBackground(),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Image.file(File(project.cutoutPath),
                fit: BoxFit.contain,
                cacheWidth: 360,
                errorBuilder: (_, __, ___) =>
                    Icon(Icons.image_outlined, color: scheme.outline)),
          ),
          if (selected)
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.25),
                border: Border.all(color: scheme.primary, width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.check_circle, color: scheme.primary),
                ),
              ),
            ),
          Positioned(
            right: 0,
            top: 0,
            child: IconButton(
              tooltip: project.favorite ? l.unfavourite : l.favourite,
              onPressed: onFavourite,
              icon: Icon(project.favorite ? Icons.star : Icons.star_border,
                  color: project.favorite ? scheme.primary : scheme.outline),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Empty({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: theme.colorScheme.outline),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        ]),
      ),
    );
  }
}
