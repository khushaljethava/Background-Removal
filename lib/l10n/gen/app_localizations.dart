import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Photo Background Cleaner AI'**
  String get appName;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get navProjects;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @headline.
  ///
  /// In en, this message translates to:
  /// **'Remove backgrounds. Privately.'**
  String get headline;

  /// No description provided for @onboardingBody.
  ///
  /// In en, this message translates to:
  /// **'Your photos never leave your phone. Try it in airplane mode.'**
  String get onboardingBody;

  /// No description provided for @onboardingPoint1.
  ///
  /// In en, this message translates to:
  /// **'Works offline, right on your phone'**
  String get onboardingPoint1;

  /// No description provided for @onboardingPoint2.
  ///
  /// In en, this message translates to:
  /// **'Nothing is uploaded, ever'**
  String get onboardingPoint2;

  /// No description provided for @onboardingPoint3.
  ///
  /// In en, this message translates to:
  /// **'Free to use, every feature'**
  String get onboardingPoint3;

  /// No description provided for @choosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @privacyLine.
  ///
  /// In en, this message translates to:
  /// **'Photos never leave your phone · works offline'**
  String get privacyLine;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @several.
  ///
  /// In en, this message translates to:
  /// **'Several'**
  String get several;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @betterResults.
  ///
  /// In en, this message translates to:
  /// **'Get better results'**
  String get betterResults;

  /// No description provided for @tipsTitle.
  ///
  /// In en, this message translates to:
  /// **'Tips for clean cut-outs'**
  String get tipsTitle;

  /// No description provided for @tip1.
  ///
  /// In en, this message translates to:
  /// **'Pick photos where the subject stands out from the background.'**
  String get tip1;

  /// No description provided for @tip2.
  ///
  /// In en, this message translates to:
  /// **'People, pets and products work best.'**
  String get tip2;

  /// No description provided for @tip3.
  ///
  /// In en, this message translates to:
  /// **'Use Touch up in the editor to fix small spots by hand.'**
  String get tip3;

  /// No description provided for @openProject.
  ///
  /// In en, this message translates to:
  /// **'Open project'**
  String get openProject;

  /// No description provided for @removingBackground.
  ///
  /// In en, this message translates to:
  /// **'Removing background…'**
  String get removingBackground;

  /// No description provided for @happeningOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Happening on your phone'**
  String get happeningOnPhone;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @noSubjectTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find a clear subject'**
  String get noSubjectTitle;

  /// No description provided for @noSubjectBody.
  ///
  /// In en, this message translates to:
  /// **'Try a photo where the person or object stands out from the background.'**
  String get noSubjectBody;

  /// No description provided for @tryAnotherPhoto.
  ///
  /// In en, this message translates to:
  /// **'Try another photo'**
  String get tryAnotherPhoto;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work'**
  String get errorTitle;

  /// No description provided for @errorBody.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t finish this photo. A smaller version usually works on phones with less memory.'**
  String get errorBody;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @trySmaller.
  ///
  /// In en, this message translates to:
  /// **'Try a smaller version'**
  String get trySmaller;

  /// No description provided for @autoSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save to Photos automatically. You can still save it from the editor.'**
  String get autoSaveFailed;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @favourite.
  ///
  /// In en, this message translates to:
  /// **'Favourite'**
  String get favourite;

  /// No description provided for @unfavourite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favourites'**
  String get unfavourite;

  /// No description provided for @deleteProject.
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get deleteProject;

  /// No description provided for @deleteProjectBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the cut-out from this app. Photos you saved stay in your gallery.'**
  String get deleteProjectBody;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @holdToSeeOriginal.
  ///
  /// In en, this message translates to:
  /// **'Hold to see original'**
  String get holdToSeeOriginal;

  /// No description provided for @toolBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get toolBackground;

  /// No description provided for @toolShadow.
  ///
  /// In en, this message translates to:
  /// **'Shadow'**
  String get toolShadow;

  /// No description provided for @toolOutline.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get toolOutline;

  /// No description provided for @toolTouchUp.
  ///
  /// In en, this message translates to:
  /// **'Touch up'**
  String get toolTouchUp;

  /// No description provided for @toolCrop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get toolCrop;

  /// No description provided for @toolSizes.
  ///
  /// In en, this message translates to:
  /// **'Sizes'**
  String get toolSizes;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @saveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as {format}'**
  String saveAs(String format);

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get preparing;

  /// No description provided for @savedToPhotos.
  ///
  /// In en, this message translates to:
  /// **'Saved to Photos'**
  String get savedToPhotos;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied. Paste it into any app.'**
  String get copied;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save to Photos. Check the app\'s Photos permission.'**
  String get saveFailed;

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get actionFailed;

  /// No description provided for @bgNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get bgNone;

  /// No description provided for @bgWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get bgWhite;

  /// No description provided for @bgBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get bgBlack;

  /// No description provided for @bgCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom colour'**
  String get bgCustom;

  /// No description provided for @bgBlur.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get bgBlur;

  /// No description provided for @bgPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo…'**
  String get bgPhoto;

  /// No description provided for @bgColours.
  ///
  /// In en, this message translates to:
  /// **'Colours'**
  String get bgColours;

  /// No description provided for @bgGradients.
  ///
  /// In en, this message translates to:
  /// **'Gradients'**
  String get bgGradients;

  /// No description provided for @bgOther.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get bgOther;

  /// No description provided for @pickColour.
  ///
  /// In en, this message translates to:
  /// **'Pick a colour'**
  String get pickColour;

  /// No description provided for @useColour.
  ///
  /// In en, this message translates to:
  /// **'Use colour'**
  String get useColour;

  /// No description provided for @hue.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get hue;

  /// No description provided for @brightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get brightness;

  /// No description provided for @outlineColour.
  ///
  /// In en, this message translates to:
  /// **'Outline colour'**
  String get outlineColour;

  /// No description provided for @auto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get auto;

  /// No description provided for @exportFor.
  ///
  /// In en, this message translates to:
  /// **'Save a ready-made size'**
  String get exportFor;

  /// No description provided for @presetSaved.
  ///
  /// In en, this message translates to:
  /// **'{name} saved to Photos'**
  String presetSaved(String name);

  /// No description provided for @shareText.
  ///
  /// In en, this message translates to:
  /// **'Made with {appName}'**
  String shareText(String appName);

  /// No description provided for @projectMissing.
  ///
  /// In en, this message translates to:
  /// **'This project is no longer available.'**
  String get projectMissing;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @erase.
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get erase;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @brushSize.
  ///
  /// In en, this message translates to:
  /// **'Brush size'**
  String get brushSize;

  /// No description provided for @softenEdges.
  ///
  /// In en, this message translates to:
  /// **'Soften edges'**
  String get softenEdges;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @touchUpHint.
  ///
  /// In en, this message translates to:
  /// **'One finger paints · two fingers zoom and move'**
  String get touchUpHint;

  /// No description provided for @batchTitle.
  ///
  /// In en, this message translates to:
  /// **'{count} photos'**
  String batchTitle(int count);

  /// No description provided for @batchProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String batchProgress(int done, int total);

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @stopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get stopped;

  /// No description provided for @saveAll.
  ///
  /// In en, this message translates to:
  /// **'Save all'**
  String get saveAll;

  /// No description provided for @shareAll.
  ///
  /// In en, this message translates to:
  /// **'Share all'**
  String get shareAll;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @noClearSubject.
  ///
  /// In en, this message translates to:
  /// **'No clear subject'**
  String get noClearSubject;

  /// No description provided for @didntWork.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t work'**
  String get didntWork;

  /// No description provided for @tapToEdit.
  ///
  /// In en, this message translates to:
  /// **'Tap a photo to edit it'**
  String get tapToEdit;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterFavourites.
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get filterFavourites;

  /// No description provided for @noProjects.
  ///
  /// In en, this message translates to:
  /// **'No projects yet. Your cut-outs will show up here.'**
  String get noProjects;

  /// No description provided for @noFavourites.
  ///
  /// In en, this message translates to:
  /// **'No favourites yet'**
  String get noFavourites;

  /// No description provided for @deleteCount.
  ///
  /// In en, this message translates to:
  /// **'Delete ({count})'**
  String deleteCount(int count);

  /// No description provided for @deleteProjectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {count, plural, =1{1 project} other{{count} projects}}?'**
  String deleteProjectsTitle(int count);

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAll;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @clearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get clearSelection;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @savingSection.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get savingSection;

  /// No description provided for @defaultFormat.
  ///
  /// In en, this message translates to:
  /// **'Default format'**
  String get defaultFormat;

  /// No description provided for @formatPngHint.
  ///
  /// In en, this message translates to:
  /// **'PNG keeps the background transparent'**
  String get formatPngHint;

  /// No description provided for @jpgQuality.
  ///
  /// In en, this message translates to:
  /// **'JPG quality'**
  String get jpgQuality;

  /// No description provided for @autoSave.
  ///
  /// In en, this message translates to:
  /// **'Save to Photos automatically'**
  String get autoSave;

  /// No description provided for @autoSaveHint.
  ///
  /// In en, this message translates to:
  /// **'Every cut-out goes to your gallery right away'**
  String get autoSaveHint;

  /// No description provided for @removeAdsSection.
  ///
  /// In en, this message translates to:
  /// **'Remove ads'**
  String get removeAdsSection;

  /// No description provided for @removeAdsBody.
  ///
  /// In en, this message translates to:
  /// **'Every feature stays free. Pay once to never see ads again.'**
  String get removeAdsBody;

  /// No description provided for @removeAdsButton.
  ///
  /// In en, this message translates to:
  /// **'Remove ads · {price}'**
  String removeAdsButton(String price);

  /// No description provided for @restorePurchase.
  ///
  /// In en, this message translates to:
  /// **'Restore purchase'**
  String get restorePurchase;

  /// No description provided for @storeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The store isn\'t available right now. Try again later.'**
  String get storeUnavailable;

  /// No description provided for @adsRemoved.
  ///
  /// In en, this message translates to:
  /// **'Ads removed. Thank you!'**
  String get adsRemoved;

  /// No description provided for @privacySection.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacySection;

  /// No description provided for @privacyPhotos.
  ///
  /// In en, this message translates to:
  /// **'Your photos never leave your phone'**
  String get privacyPhotos;

  /// No description provided for @privacyAds.
  ///
  /// In en, this message translates to:
  /// **'Ads by Google AdMob in the free version'**
  String get privacyAds;

  /// No description provided for @privacyPurchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases through Google Play'**
  String get privacyPurchases;

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @rateApp.
  ///
  /// In en, this message translates to:
  /// **'Rate the app'**
  String get rateApp;

  /// No description provided for @eraserTitle.
  ///
  /// In en, this message translates to:
  /// **'Erase objects'**
  String get eraserTitle;

  /// No description provided for @eraserHint.
  ///
  /// In en, this message translates to:
  /// **'Brush over anything you want to remove'**
  String get eraserHint;

  /// No description provided for @eraseButton.
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get eraseButton;

  /// No description provided for @erasing.
  ///
  /// In en, this message translates to:
  /// **'Erasing…'**
  String get erasing;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @removeBackgroundNext.
  ///
  /// In en, this message translates to:
  /// **'Remove background next'**
  String get removeBackgroundNext;

  /// No description provided for @discardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardTitle;

  /// No description provided for @discardBody.
  ///
  /// In en, this message translates to:
  /// **'Your erasures will be lost.'**
  String get discardBody;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @eraseFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t erase that. Try a smaller area.'**
  String get eraseFailed;

  /// No description provided for @eraserCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remove people or things from any photo'**
  String get eraserCardSubtitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
