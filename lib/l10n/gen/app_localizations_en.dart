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

  @override
  String get back => 'Back';

  @override
  String get undo => 'Undo';

  @override
  String get more => 'More';

  @override
  String get favourite => 'Favourite';

  @override
  String get unfavourite => 'Remove from favourites';

  @override
  String get deleteProject => 'Delete project';

  @override
  String get deleteProjectBody =>
      'This removes the cut-out from this app. Photos you saved stay in your gallery.';

  @override
  String get delete => 'Delete';

  @override
  String get holdToSeeOriginal => 'Hold to see original';

  @override
  String get toolBackground => 'Background';

  @override
  String get toolShadow => 'Shadow';

  @override
  String get toolOutline => 'Outline';

  @override
  String get toolTouchUp => 'Touch up';

  @override
  String get toolCrop => 'Crop';

  @override
  String get toolSizes => 'Sizes';

  @override
  String get save => 'Save';

  @override
  String get share => 'Share';

  @override
  String get copy => 'Copy';

  @override
  String saveAs(String format) {
    return 'Save as $format';
  }

  @override
  String get saving => 'Saving…';

  @override
  String get preparing => 'Preparing…';

  @override
  String get savedToPhotos => 'Saved to Photos';

  @override
  String get copied => 'Copied. Paste it into any app.';

  @override
  String get saveFailed =>
      'Couldn\'t save to Photos. Check the app\'s Photos permission.';

  @override
  String get actionFailed => 'Something went wrong. Please try again.';

  @override
  String get bgNone => 'None';

  @override
  String get bgWhite => 'White';

  @override
  String get bgBlack => 'Black';

  @override
  String get bgCustom => 'Custom colour';

  @override
  String get bgBlur => 'Blur';

  @override
  String get bgPhoto => 'Photo…';

  @override
  String get bgColours => 'Colours';

  @override
  String get bgGradients => 'Gradients';

  @override
  String get bgOther => 'More';

  @override
  String get pickColour => 'Pick a colour';

  @override
  String get useColour => 'Use colour';

  @override
  String get hue => 'Colour';

  @override
  String get brightness => 'Brightness';

  @override
  String get outlineColour => 'Outline colour';

  @override
  String get auto => 'Auto';

  @override
  String get exportFor => 'Save a ready-made size';

  @override
  String presetSaved(String name) {
    return '$name saved to Photos';
  }

  @override
  String shareText(String appName) {
    return 'Made with $appName';
  }

  @override
  String get projectMissing => 'This project is no longer available.';

  @override
  String get done => 'Done';

  @override
  String get erase => 'Erase';

  @override
  String get restore => 'Restore';

  @override
  String get brushSize => 'Brush size';

  @override
  String get softenEdges => 'Soften edges';

  @override
  String get apply => 'Apply';

  @override
  String get touchUpHint => 'One finger paints · two fingers zoom and move';

  @override
  String batchTitle(int count) {
    return '$count photos';
  }

  @override
  String batchProgress(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get stop => 'Stop';

  @override
  String get stopped => 'Stopped';

  @override
  String get saveAll => 'Save all';

  @override
  String get shareAll => 'Share all';

  @override
  String get saved => 'Saved';

  @override
  String get noClearSubject => 'No clear subject';

  @override
  String get didntWork => 'Didn\'t work';

  @override
  String get tapToEdit => 'Tap a photo to edit it';

  @override
  String get filterAll => 'All';

  @override
  String get filterFavourites => 'Favourites';

  @override
  String get noProjects => 'No projects yet. Your cut-outs will show up here.';

  @override
  String get noFavourites => 'No favourites yet';

  @override
  String deleteCount(int count) {
    return 'Delete ($count)';
  }

  @override
  String deleteProjectsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count projects',
      one: '1 project',
    );
    return 'Delete $_temp0?';
  }

  @override
  String get deleteAll => 'Delete all';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'System';

  @override
  String get savingSection => 'Saving';

  @override
  String get defaultFormat => 'Default format';

  @override
  String get formatPngHint => 'PNG keeps the background transparent';

  @override
  String get jpgQuality => 'JPG quality';

  @override
  String get autoSave => 'Save to Photos automatically';

  @override
  String get autoSaveHint => 'Every cut-out goes to your gallery right away';

  @override
  String get removeAdsSection => 'Remove ads';

  @override
  String get removeAdsBody =>
      'Every feature stays free. Pay once to never see ads again.';

  @override
  String removeAdsButton(String price) {
    return 'Remove ads · $price';
  }

  @override
  String get restorePurchase => 'Restore purchase';

  @override
  String get storeUnavailable =>
      'The store isn\'t available right now. Try again later.';

  @override
  String get adsRemoved => 'Ads removed. Thank you!';

  @override
  String get privacySection => 'Privacy';

  @override
  String get privacyPhotos => 'Your photos never leave your phone';

  @override
  String get privacyAds => 'Ads by Google AdMob in the free version';

  @override
  String get privacyPurchases => 'Purchases through Google Play';

  @override
  String get aboutSection => 'About';

  @override
  String get version => 'Version';

  @override
  String get rateApp => 'Rate the app';

  @override
  String get eraserTitle => 'Erase objects';

  @override
  String get eraserHint => 'Brush over anything you want to remove';

  @override
  String get eraseButton => 'Erase';

  @override
  String get erasing => 'Erasing…';

  @override
  String get clear => 'Clear';

  @override
  String get removeBackgroundNext => 'Remove background next';

  @override
  String get discardTitle => 'Discard changes?';

  @override
  String get discardBody => 'Your erasures will be lost.';

  @override
  String get discard => 'Discard';

  @override
  String get eraseFailed => 'Couldn\'t erase that. Try a smaller area.';

  @override
  String get eraserCardSubtitle => 'Remove people or things from any photo';
}
