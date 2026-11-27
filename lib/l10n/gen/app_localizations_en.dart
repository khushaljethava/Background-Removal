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

  @override
  String get privacyLine => 'Photos never leave your phone · works offline';

  @override
  String get camera => 'Camera';

  @override
  String get several => 'Several';

  @override
  String get recent => 'Recent';

  @override
  String get seeAll => 'See all';

  @override
  String get betterResults => 'Get better results';

  @override
  String get tipsTitle => 'Tips for clean cut-outs';

  @override
  String get tip1 =>
      'Pick photos where the subject stands out from the background.';

  @override
  String get tip2 => 'People, pets and products work best.';

  @override
  String get tip3 => 'Use Touch up in the editor to fix small spots by hand.';

  @override
  String get openProject => 'Open project';

  @override
  String get removingBackground => 'Removing background…';

  @override
  String get happeningOnPhone => 'Happening on your phone';

  @override
  String get cancel => 'Cancel';

  @override
  String get noSubjectTitle => 'We couldn\'t find a clear subject';

  @override
  String get noSubjectBody =>
      'Try a photo where the person or object stands out from the background.';

  @override
  String get tryAnotherPhoto => 'Try another photo';

  @override
  String get errorTitle => 'That didn\'t work';

  @override
  String get errorBody =>
      'We couldn\'t finish this photo. A smaller version usually works on phones with less memory.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get trySmaller => 'Try a smaller version';

  @override
  String get autoSaveFailed =>
      'Couldn\'t save to Photos automatically. You can still save it from the editor.';
}
