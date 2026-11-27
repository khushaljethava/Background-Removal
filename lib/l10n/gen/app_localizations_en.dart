// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Photo Background Cleaner AI';

  @override
  String get navHome => 'Home';

  @override
  String get navProjects => 'Projects';

  @override
  String get navSettings => 'Settings';

  @override
  String get headline => 'Remove backgrounds. Privately.';

  @override
  String get onboardingBody =>
      'Your photos never leave your phone. Try it in airplane mode.';

  @override
  String get onboardingPoint1 => 'Works offline, right on your phone';

  @override
  String get onboardingPoint2 => 'Nothing is uploaded, ever';

  @override
  String get onboardingPoint3 => 'Free to use, every feature';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get skip => 'Skip';
}
