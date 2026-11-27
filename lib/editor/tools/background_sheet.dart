import 'package:flutter/material.dart';
import '../../l10n/gen/app_localizations.dart';
import '../backgrounds.dart';
import '../edit_state.dart';

/// What the user picked in the background sheet.
sealed class BackgroundChoice {
  const BackgroundChoice();
}

/// A ready background layer (none, colour, gradient, blur).
class LayerChoice extends BackgroundChoice {
  final BackgroundLayer layer;
  const LayerChoice(this.layer);
}

/// "Custom colour…" — open the colour picker.
class CustomColorChoice extends BackgroundChoice {
  const CustomColorChoice();
}

/// "Photo…" — pick a background photo.
class PhotoChoice extends BackgroundChoice {
  const PhotoChoice();
}

const _swatches = <int>[
  0xFFF44336,
  0xFFFF9800,
  0xFFFFEB3B,
  0xFF4CAF50,
  0xFF00BCD4,
  0xFF2196F3,
  0xFF9C27B0,
  0xFFF8BBD0,
];

Future<BackgroundChoice?> showBackgroundSheet(BuildContext context,
        {required BackgroundLayer current, required bool hasOriginal}) =>
    showModalBottomSheet<BackgroundChoice>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final l = AppLocalizations.of(context);
        final theme = Theme.of(context);
        void pick(BackgroundChoice c) => Navigator.pop(context, c);
        Widget chip(String key, String label,
                {required bool selected,
                required BackgroundChoice? choice,
                Widget? avatar}) =>
            ChoiceChip(
              key: ValueKey(key),
              label: Text(label),
              avatar: avatar,
              selected: selected,
              onSelected: choice == null ? null : (_) => pick(choice),
            );
        Widget dot(Color c) => CircleAvatar(
            backgroundColor: c,
            radius: 10,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.colorScheme.outline))));
        bool isColor(int c) =>
            current.kind == BackgroundKind.color && current.color == c;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.toolBackground, style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  chip('bg-none', l.bgNone,
                      selected: current.kind == BackgroundKind.none,
                      choice: const LayerChoice(BackgroundLayer())),
                  chip('bg-white', l.bgWhite,
                      avatar: dot(Colors.white),
                      selected: isColor(0xFFFFFFFF),
                      choice: const LayerChoice(BackgroundLayer(
                          kind: BackgroundKind.color, color: 0xFFFFFFFF))),
                  chip('bg-black', l.bgBlack,
                      avatar: dot(Colors.black),
                      selected: isColor(0xFF000000),
                      choice: const LayerChoice(BackgroundLayer(
                          kind: BackgroundKind.color, color: 0xFF000000))),
                  chip('bg-blur', l.bgBlur,
                      avatar: const Icon(Icons.blur_on, size: 18),
                      selected: current.kind == BackgroundKind.blur,
                      choice: hasOriginal
                          ? const LayerChoice(
                              BackgroundLayer(kind: BackgroundKind.blur))
                          : null),
                  chip('bg-photo', l.bgPhoto,
                      avatar: const Icon(Icons.image_outlined, size: 18),
                      selected: current.kind == BackgroundKind.photo,
                      choice: const PhotoChoice()),
                ]),
                const SizedBox(height: 20),
                Text(l.bgColours, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final c in _swatches)
                    chip('bg-color-$c', '',
                        avatar: dot(Color(c)),
                        selected: isColor(c),
                        choice: LayerChoice(BackgroundLayer(
                            kind: BackgroundKind.color, color: c))),
                  chip('bg-custom', l.bgCustom,
                      avatar: const Icon(Icons.palette_outlined, size: 18),
                      selected: false,
                      choice: const CustomColorChoice()),
                ]),
                const SizedBox(height: 20),
                Text(l.bgGradients, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (i, (label, gradient))
                      in kBackgroundGradients.indexed)
                    chip('bg-gradient-$i', label,
                        avatar: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, gradient: gradient)),
                        selected: current.kind == BackgroundKind.gradient &&
                            current.gradientIndex == i,
                        choice: LayerChoice(BackgroundLayer(
                            kind: BackgroundKind.gradient, gradientIndex: i))),
                ]),
              ],
            ),
          ),
        );
      },
    );
