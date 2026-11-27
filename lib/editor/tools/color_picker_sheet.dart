import 'package:flutter/material.dart';
import '../../l10n/gen/app_localizations.dart';

/// Hue + brightness picker. Pops the chosen ARGB colour, or null.
Future<int?> showColorPickerSheet(BuildContext context, {int? initial}) =>
    showModalBottomSheet<int>(
      context: context,
      builder: (_) => _ColorPicker(initial: initial ?? 0xFF14A38B),
    );

class _ColorPicker extends StatefulWidget {
  final int initial;
  const _ColorPicker({required this.initial});

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(Color(widget.initial));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final color = _hsv.toColor();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.pickColour, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Container(
              height: 64,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant),
              ),
            ),
            const SizedBox(height: 16),
            Text(l.hue),
            Slider(
              value: _hsv.hue,
              max: 360,
              onChanged: (v) => setState(() => _hsv = _hsv
                  .withHue(v)
                  .withSaturation(
                      _hsv.saturation == 0 ? 0.8 : _hsv.saturation)),
            ),
            Text(l.brightness),
            Slider(
              value: _hsv.value,
              onChanged: (v) => setState(() => _hsv = _hsv.withValue(v)),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context, color.toARGB32()),
              child: Text(l.useColour),
            ),
          ],
        ),
      ),
    );
  }
}
