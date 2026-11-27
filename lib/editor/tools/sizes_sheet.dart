import 'package:flutter/material.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/image_processing_service.dart';

/// Ready-made export sizes. Pops the chosen preset, or null.
Future<ExportPreset?> showSizesSheet(BuildContext context) =>
    showModalBottomSheet<ExportPreset>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(AppLocalizations.of(context).exportFor,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              for (final p in ExportPreset.all)
                ListTile(
                  leading: const Icon(Icons.photo_size_select_large),
                  title: Text(p.label),
                  subtitle: Text(p.description),
                  onTap: () => Navigator.pop(context, p),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
