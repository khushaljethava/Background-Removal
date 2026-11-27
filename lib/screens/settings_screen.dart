import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/app_state_service.dart';
import '../services/pro_service.dart';

/// Settings in plain words: look, saving, remove ads, privacy, about.
class SettingsScreen extends StatefulWidget {
  final Future<PackageInfo> Function() packageInfo;
  const SettingsScreen(
      {super.key, this.packageInfo = PackageInfo.fromPlatform});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _app = AppStateService();
  late final Future<PackageInfo> _info = widget.packageInfo();
  late double _quality = _app.jpegQuality.toDouble();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);

    Widget section(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: theme.colorScheme.primary)),
              ),
              Card(child: Column(children: children)),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l.navSettings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          section(l.appearance, [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'light', label: Text(l.themeLight)),
                    ButtonSegment(value: 'dark', label: Text(l.themeDark)),
                    ButtonSegment(value: 'system', label: Text(l.themeSystem)),
                  ],
                  selected: {_app.themeMode},
                  onSelectionChanged: (s) async {
                    await _app.setThemeMode(s.first);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
          ]),
          section(l.savingSection, [
            ListTile(
              title: Text(l.defaultFormat),
              subtitle: Text(l.formatPngHint),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'PNG', label: Text('PNG')),
                  ButtonSegment(value: 'JPEG', label: Text('JPG')),
                ],
                selected: {_app.exportFormat},
                onSelectionChanged: (s) async {
                  await _app.setExportFormat(s.first);
                  if (mounted) setState(() {});
                },
              ),
            ),
            ListTile(
              title: Text(l.jpgQuality),
              trailing: Text('${_quality.round()}'),
              subtitle: Slider(
                value: _quality,
                min: 60,
                max: 100,
                divisions: 8,
                label: '${_quality.round()}',
                onChanged: (v) => setState(() => _quality = v),
                onChangeEnd: (v) => _app.setJpegQuality(v.round()),
              ),
            ),
            SwitchListTile(
              title: Text(l.autoSave),
              subtitle: Text(l.autoSaveHint),
              value: _app.autoSaveToGallery,
              onChanged: (v) async {
                await _app.setAutoSaveToGallery(v);
                if (mounted) setState(() {});
              },
            ),
          ]),
          section(l.removeAdsSection, [const _RemoveAds()]),
          section(l.privacySection, [
            for (final (icon, text) in [
              (Icons.lock_outline, l.privacyPhotos),
              (Icons.campaign_outlined, l.privacyAds),
              (Icons.shopping_bag_outlined, l.privacyPurchases),
            ])
              ListTile(leading: Icon(icon), title: Text(text)),
          ]),
          section(l.aboutSection, [
            FutureBuilder<PackageInfo>(
              future: _info,
              builder: (context, snap) => ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l.version),
                trailing: Text(snap.hasData
                    ? '${snap.data!.version} (${snap.data!.buildNumber})'
                    : ''),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: Text(l.rateApp),
              onTap: () => InAppReview.instance.openStoreListing(),
            ),
          ]),
        ],
      ),
    );
  }
}

class _RemoveAds extends StatelessWidget {
  const _RemoveAds();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final pro = ProService();
    return ValueListenableBuilder<bool>(
      valueListenable: AppStateService.proNotifier,
      builder: (context, isPro, _) {
        if (isPro) {
          return ListTile(
            leading: Icon(Icons.favorite,
                color: Theme.of(context).colorScheme.primary),
            title: Text(l.adsRemoved),
          );
        }
        return ValueListenableBuilder<ProductDetails?>(
          valueListenable: pro.product,
          builder: (context, product, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.removeAdsBody),
                const SizedBox(height: 12),
                if (product == null)
                  Text(l.storeUnavailable,
                      style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant))
                else
                  FilledButton(
                    onPressed: pro.buy,
                    child: Text(l.removeAdsButton(product.price)),
                  ),
                ValueListenableBuilder<String?>(
                  valueListenable: pro.error,
                  builder: (context, err, _) => err == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(err,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                        ),
                ),
                TextButton(
                    onPressed: pro.restore, child: Text(l.restorePurchase)),
              ],
            ),
          ),
        );
      },
    );
  }
}
