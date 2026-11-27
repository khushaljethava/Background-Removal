import 'package:flutter/material.dart';
import '../l10n/gen/app_localizations.dart';

/// One screen: the privacy promise and a way straight in.
class OnboardingScreen extends StatelessWidget {
  final VoidCallback onSkip;
  final VoidCallback onChoosePhoto;

  const OnboardingScreen(
      {super.key, required this.onSkip, required this.onChoosePhoto});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: onSkip, child: Text(l.skip)),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.lock_outline,
                          size: 52, color: scheme.onPrimaryContainer),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(l.headline,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Text(l.onboardingBody,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 28),
                  for (final point in [
                    l.onboardingPoint1,
                    l.onboardingPoint2,
                    l.onboardingPoint3,
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Icon(Icons.check_circle, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                            child:
                                Text(point, style: theme.textTheme.bodyLarge)),
                      ]),
                    ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    onPressed: onChoosePhoto,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(l.choosePhoto),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
