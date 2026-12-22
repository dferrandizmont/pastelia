import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppL10n
/// returned by `AppL10n.of(context)`.
///
/// Applications need to include `AppL10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppL10n.localizationsDelegates,
///   supportedLocales: AppL10n.supportedLocales,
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
/// be consistent with the languages listed in the AppL10n.supportedLocales
/// property.
abstract class AppL10n {
  AppL10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppL10n of(BuildContext context) {
    return Localizations.of<AppL10n>(context, AppL10n)!;
  }

  static const LocalizationsDelegate<AppL10n> delegate = _AppL10nDelegate();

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
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
  ];

  /// App name. Never translated.
  ///
  /// In en, this message translates to:
  /// **'Pastelia'**
  String get appTitle;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @surpriseMe.
  ///
  /// In en, this message translates to:
  /// **'Surprise me'**
  String get surpriseMe;

  /// No description provided for @favoritesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favoritesTooltip;

  /// No description provided for @settingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTooltip;

  /// No description provided for @styleMalla.
  ///
  /// In en, this message translates to:
  /// **'Mesh'**
  String get styleMalla;

  /// No description provided for @styleComingSoon.
  ///
  /// In en, this message translates to:
  /// **'{style}, coming soon'**
  String styleComingSoon(String style);

  /// No description provided for @wallpaperStylePending.
  ///
  /// In en, this message translates to:
  /// **'This style is coming soon.'**
  String get wallpaperStylePending;

  /// No description provided for @familyLilac.
  ///
  /// In en, this message translates to:
  /// **'Lilac'**
  String get familyLilac;

  /// No description provided for @familyPink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get familyPink;

  /// No description provided for @familyPeach.
  ///
  /// In en, this message translates to:
  /// **'Peach'**
  String get familyPeach;

  /// No description provided for @familySand.
  ///
  /// In en, this message translates to:
  /// **'Butter'**
  String get familySand;

  /// No description provided for @familyMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get familyMint;

  /// No description provided for @familyAqua.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get familyAqua;

  /// No description provided for @familyNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral'**
  String get familyNeutral;

  /// No description provided for @familyTerrosa.
  ///
  /// In en, this message translates to:
  /// **'Earthy'**
  String get familyTerrosa;

  /// No description provided for @previewToggle.
  ///
  /// In en, this message translates to:
  /// **'Clock and icons preview'**
  String get previewToggle;

  /// No description provided for @hideCard.
  ///
  /// In en, this message translates to:
  /// **'Put the card aside'**
  String get hideCard;

  /// No description provided for @showCard.
  ///
  /// In en, this message translates to:
  /// **'Bring the card back'**
  String get showCard;

  /// No description provided for @addFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get addFavorite;

  /// No description provided for @removeFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get removeFavorite;

  /// No description provided for @favoriteRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from favorites'**
  String get favoriteRemoved;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @favoriteUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Favorites can\'t be saved right now.'**
  String get favoriteUpdateFailed;

  /// No description provided for @seedLabel.
  ///
  /// In en, this message translates to:
  /// **'Seed {seed}'**
  String seedLabel(int seed);

  /// No description provided for @seedVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Seed {seed} · version {version}'**
  String seedVersionLabel(int seed, int version);

  /// No description provided for @anotherVersion.
  ///
  /// In en, this message translates to:
  /// **'Another version'**
  String get anotherVersion;

  /// No description provided for @retouch.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get retouch;

  /// No description provided for @saveImage.
  ///
  /// In en, this message translates to:
  /// **'Save image'**
  String get saveImage;

  /// No description provided for @applyTo.
  ///
  /// In en, this message translates to:
  /// **'Apply to'**
  String get applyTo;

  /// No description provided for @targetHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get targetHome;

  /// No description provided for @targetLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get targetLock;

  /// No description provided for @targetBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get targetBoth;

  /// No description provided for @applying.
  ///
  /// In en, this message translates to:
  /// **'Applying…'**
  String get applying;

  /// No description provided for @saveToPhotos.
  ///
  /// In en, this message translates to:
  /// **'Save to Photos'**
  String get saveToPhotos;

  /// No description provided for @savingToPhotos.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get savingToPhotos;

  /// No description provided for @appliedHome.
  ///
  /// In en, this message translates to:
  /// **'Applied to the home screen.'**
  String get appliedHome;

  /// No description provided for @appliedLock.
  ///
  /// In en, this message translates to:
  /// **'Applied to the lock screen.'**
  String get appliedLock;

  /// No description provided for @appliedBoth.
  ///
  /// In en, this message translates to:
  /// **'Applied to the home and lock screens.'**
  String get appliedBoth;

  /// No description provided for @appliedNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Applied, but Pastelia couldn\'t note it down, so the status may be out of date.'**
  String get appliedNotRecorded;

  /// No description provided for @imageSaved.
  ///
  /// In en, this message translates to:
  /// **'Image saved to your gallery.'**
  String get imageSaved;

  /// No description provided for @noMoreVersions.
  ///
  /// In en, this message translates to:
  /// **'This wallpaper has no more valid versions.'**
  String get noMoreVersions;

  /// No description provided for @errorDenied.
  ///
  /// In en, this message translates to:
  /// **'Pastelia doesn\'t have permission to do that. Check the permissions in your device settings.'**
  String get errorDenied;

  /// No description provided for @errorIo.
  ///
  /// In en, this message translates to:
  /// **'The image couldn\'t be written. Check that your device has free space.'**
  String get errorIo;

  /// No description provided for @errorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Your device doesn\'t support this action.'**
  String get errorUnsupported;

  /// No description provided for @errorUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This feature isn\'t available on this device.'**
  String get errorUnavailable;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get errorUnknown;

  /// No description provided for @softness.
  ///
  /// In en, this message translates to:
  /// **'Softness'**
  String get softness;

  /// No description provided for @grain.
  ///
  /// In en, this message translates to:
  /// **'Grain'**
  String get grain;

  /// No description provided for @amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @sampleCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get sampleCamera;

  /// No description provided for @sampleMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get sampleMessages;

  /// No description provided for @samplePhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get samplePhone;

  /// No description provided for @samplePhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get samplePhotos;

  /// No description provided for @savedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved to Photos'**
  String get savedTitle;

  /// No description provided for @savedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Now set it as your wallpaper from Settings.'**
  String get savedSubtitle;

  /// No description provided for @savedStep1.
  ///
  /// In en, this message translates to:
  /// **'Open **Settings** on iOS and go to **Wallpaper**.'**
  String get savedStep1;

  /// No description provided for @savedStep2.
  ///
  /// In en, this message translates to:
  /// **'Tap **Add New Wallpaper** and choose **Photos**.'**
  String get savedStep2;

  /// No description provided for @savedStep3.
  ///
  /// In en, this message translates to:
  /// **'Pick this image and tap **Add**.'**
  String get savedStep3;

  /// No description provided for @favoritesTitle.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favoritesTitle;

  /// No description provided for @favoritesNote.
  ///
  /// In en, this message translates to:
  /// **'Pastelia saves your favorites on your device.'**
  String get favoritesNote;

  /// No description provided for @favoritesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get favoritesEmptyTitle;

  /// No description provided for @favoritesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Tap the heart on any wallpaper to keep it here. It\'s saved as a recipe, so it takes almost no space.'**
  String get favoritesEmptyBody;

  /// No description provided for @goToGallery.
  ///
  /// In en, this message translates to:
  /// **'Go to the gallery'**
  String get goToGallery;

  /// No description provided for @favoritesEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get favoritesEdit;

  /// No description provided for @favoritesReorderHint.
  ///
  /// In en, this message translates to:
  /// **'Press and hold a wallpaper, then drag it to reorder.'**
  String get favoritesReorderHint;

  /// No description provided for @removeFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove wallpaper {style}, seed {seed}, from favorites'**
  String removeFromFavorites(String style, int seed);

  /// No description provided for @moveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get moveEarlier;

  /// No description provided for @moveLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get moveLater;

  /// No description provided for @favoritesRecovered.
  ///
  /// In en, this message translates to:
  /// **'The favorites file was damaged, so Pastelia started a new list. The original is kept on this device.'**
  String get favoritesRecovered;

  /// No description provided for @storageReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Pastelia can\'t save data on this device right now. You can still look around.'**
  String get storageReadOnly;

  /// No description provided for @rotationTitle.
  ///
  /// In en, this message translates to:
  /// **'Rotation'**
  String get rotationTitle;

  /// No description provided for @rotationIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'A wallpaper that changes by itself'**
  String get rotationIntroTitle;

  /// No description provided for @rotationIntroBody.
  ///
  /// In en, this message translates to:
  /// **'It is an animated wallpaper for Android: it moves from one background to the next with a soft fade.'**
  String get rotationIntroBody;

  /// No description provided for @rotationStep1.
  ///
  /// In en, this message translates to:
  /// **'Choose below when it changes and where the backgrounds come from.'**
  String get rotationStep1;

  /// No description provided for @rotationStep2.
  ///
  /// In en, this message translates to:
  /// **'Set Pastelia\'s animated wallpaper from your phone\'s wallpaper settings.'**
  String get rotationStep2;

  /// No description provided for @rotationSetWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Set the animated wallpaper'**
  String get rotationSetWallpaper;

  /// No description provided for @rotationPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing your first backgrounds…'**
  String get rotationPreparing;

  /// No description provided for @rotationPickerFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the wallpaper picker'**
  String get rotationPickerFailed;

  /// No description provided for @rotationStateOff.
  ///
  /// In en, this message translates to:
  /// **'Rotation is off'**
  String get rotationStateOff;

  /// No description provided for @rotationStateOffBody.
  ///
  /// In en, this message translates to:
  /// **'Choose when it changes to turn it on.'**
  String get rotationStateOffBody;

  /// No description provided for @rotationStateOn.
  ///
  /// In en, this message translates to:
  /// **'Rotation is on'**
  String get rotationStateOn;

  /// No description provided for @rotationStateOnlyHome.
  ///
  /// In en, this message translates to:
  /// **'Only on the Home screen. The Lock screen keeps its own wallpaper.'**
  String get rotationStateOnlyHome;

  /// No description provided for @rotationStateOnlyLock.
  ///
  /// In en, this message translates to:
  /// **'Only on the Lock screen. The Home screen keeps its own wallpaper.'**
  String get rotationStateOnlyLock;

  /// Start of the suggested file name for a favorites backup; the date and .json are added after it. Lowercase, no spaces.
  ///
  /// In en, this message translates to:
  /// **'pastelia-favorites'**
  String get backupFileBaseName;

  /// No description provided for @rotationStateOnBody.
  ///
  /// In en, this message translates to:
  /// **'{frequency} · {summary}'**
  String rotationStateOnBody(String frequency, String summary);

  /// No description provided for @rotationStatePending.
  ///
  /// In en, this message translates to:
  /// **'The animated wallpaper is not set yet'**
  String get rotationStatePending;

  /// No description provided for @rotationStatePendingBody.
  ///
  /// In en, this message translates to:
  /// **'{frequency}. Your phone still has another wallpaper, so nothing will change until you set Pastelia\'s animated wallpaper.'**
  String rotationStatePendingBody(String frequency);

  /// No description provided for @rotationStateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your wallpaper'**
  String get rotationStateChecking;

  /// No description provided for @rotationStateCheckingBody.
  ///
  /// In en, this message translates to:
  /// **'Looking for Pastelia\'s animated wallpaper on your phone.'**
  String get rotationStateCheckingBody;

  /// No description provided for @rotationStateUnknown.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t confirm your wallpaper'**
  String get rotationStateUnknown;

  /// No description provided for @rotationStateUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'Check your Home and Lock screens to see if Pastelia’s animated wallpaper is still set. If it isn’t, choose it again.'**
  String get rotationStateUnknownBody;

  /// No description provided for @rotationCountFavorites.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 background from your favorites} other{{count} backgrounds from your favorites}}'**
  String rotationCountFavorites(int count);

  /// No description provided for @rotationCountFavoritesPadded.
  ///
  /// In en, this message translates to:
  /// **'Up to {count} backgrounds: your favorites and other versions of them'**
  String rotationCountFavoritesPadded(int count);

  /// No description provided for @rotationCountSurprise.
  ///
  /// In en, this message translates to:
  /// **'{count} new backgrounds from Surprise'**
  String rotationCountSurprise(int count);

  /// No description provided for @rotationCountNoFavorites.
  ///
  /// In en, this message translates to:
  /// **'{count} new backgrounds from Surprise, since you have no favorites yet'**
  String rotationCountNoFavorites(int count);

  /// No description provided for @rotationChange.
  ///
  /// In en, this message translates to:
  /// **'When it changes'**
  String get rotationChange;

  /// No description provided for @rotationNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get rotationNever;

  /// No description provided for @rotationNeverDesc.
  ///
  /// In en, this message translates to:
  /// **'The wallpaper stays as it is.'**
  String get rotationNeverDesc;

  /// No description provided for @rotationDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get rotationDaily;

  /// No description provided for @rotationDailyDesc.
  ///
  /// In en, this message translates to:
  /// **'A different one each day.'**
  String get rotationDailyDesc;

  /// No description provided for @rotationOnUnlock.
  ///
  /// In en, this message translates to:
  /// **'Every unlock'**
  String get rotationOnUnlock;

  /// No description provided for @rotationOnUnlockDesc.
  ///
  /// In en, this message translates to:
  /// **'A new one each time you unlock your phone.'**
  String get rotationOnUnlockDesc;

  /// No description provided for @rotationSource.
  ///
  /// In en, this message translates to:
  /// **'Where the backgrounds come from'**
  String get rotationSource;

  /// No description provided for @rotationSourceFavorites.
  ///
  /// In en, this message translates to:
  /// **'My favorites'**
  String get rotationSourceFavorites;

  /// No description provided for @rotationSourceFavoritesDesc.
  ///
  /// In en, this message translates to:
  /// **'Your favorites, in a loop. With 1 or 2, it adds other versions of them, if there are any, up to 3. With none, it uses Surprise.'**
  String get rotationSourceFavoritesDesc;

  /// No description provided for @rotationSourceSurprise.
  ///
  /// In en, this message translates to:
  /// **'Surprise with your filters'**
  String get rotationSourceSurprise;

  /// No description provided for @rotationSourceSurpriseDesc.
  ///
  /// In en, this message translates to:
  /// **'{count} new backgrounds from the gallery, using the style and color filters you set there.'**
  String rotationSourceSurpriseDesc(int count);

  /// No description provided for @rotationCountTitle.
  ///
  /// In en, this message translates to:
  /// **'Number of backgrounds'**
  String get rotationCountTitle;

  /// No description provided for @rotationCountValue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 background} other{{count} backgrounds}}'**
  String rotationCountValue(int count);

  /// No description provided for @rotationCountHint.
  ///
  /// In en, this message translates to:
  /// **'More backgrounds give more variety, but they take longer to make and use more space.'**
  String get rotationCountHint;

  /// No description provided for @rotationCountNoFavoritesNote.
  ///
  /// In en, this message translates to:
  /// **'Used while you have no favorites.'**
  String get rotationCountNoFavoritesNote;

  /// No description provided for @rotationGenerateTitle.
  ///
  /// In en, this message translates to:
  /// **'Backgrounds'**
  String get rotationGenerateTitle;

  /// No description provided for @rotationGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate new backgrounds'**
  String get rotationGenerate;

  /// No description provided for @rotationGenerateDesc.
  ///
  /// In en, this message translates to:
  /// **'Replaces every background made so far with a new set.'**
  String get rotationGenerateDesc;

  /// No description provided for @rotationGenerateNeedsRotation.
  ///
  /// In en, this message translates to:
  /// **'Choose when it changes to generate backgrounds.'**
  String get rotationGenerateNeedsRotation;

  /// No description provided for @rotationGenerateConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Generate new backgrounds?'**
  String get rotationGenerateConfirmTitle;

  /// No description provided for @rotationGenerateConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Every background made so far will be discarded and a new set will be made. It can take a little while.'**
  String get rotationGenerateConfirmBody;

  /// No description provided for @rotationGenerateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get rotationGenerateConfirm;

  /// No description provided for @rotationRenewVersions.
  ///
  /// In en, this message translates to:
  /// **'Refresh the extra versions'**
  String get rotationRenewVersions;

  /// No description provided for @rotationRenewDesc.
  ///
  /// In en, this message translates to:
  /// **'Your favorites stay as they are. Only the extra versions that fill out the rotation change.'**
  String get rotationRenewDesc;

  /// No description provided for @rotationRenewConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Refresh the extra versions?'**
  String get rotationRenewConfirmTitle;

  /// No description provided for @rotationRenewConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Your favorites won\'t change. New versions will be created. This may take a moment.'**
  String get rotationRenewConfirmBody;

  /// No description provided for @rotationRenewConfirm.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get rotationRenewConfirm;

  /// No description provided for @rotationNothingToRenew.
  ///
  /// In en, this message translates to:
  /// **'Rotation uses your favorites exactly as they are, so there is nothing new to generate.'**
  String get rotationNothingToRenew;

  /// No description provided for @rotationNothingToRenewHint.
  ///
  /// In en, this message translates to:
  /// **'Edit your favorites or choose Surprise to change the backgrounds.'**
  String get rotationNothingToRenewHint;

  /// No description provided for @rotationEditFavorites.
  ///
  /// In en, this message translates to:
  /// **'Change favorites'**
  String get rotationEditFavorites;

  /// No description provided for @rotationRecentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get rotationRecentTitle;

  /// No description provided for @rotationRecentDesc.
  ///
  /// In en, this message translates to:
  /// **'The latest backgrounds your phone showed, newest first. Tap one to save it, tweak it or set it.'**
  String get rotationRecentDesc;

  /// No description provided for @rotationRecentOpenFavorite.
  ///
  /// In en, this message translates to:
  /// **'Open wallpaper {style}, seed {seed}, already in your favorites'**
  String rotationRecentOpenFavorite(String style, int seed);

  /// No description provided for @rotationRecentOpenFavoriteAmong.
  ///
  /// In en, this message translates to:
  /// **'Open wallpaper {style}, seed {seed}, {detail}, already in your favorites'**
  String rotationRecentOpenFavoriteAmong(String style, int seed, String detail);

  /// No description provided for @rotationRegenerateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the new backgrounds. Try again in a moment.'**
  String get rotationRegenerateFailed;

  /// No description provided for @rotationProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Making your backgrounds'**
  String get rotationProgressTitle;

  /// No description provided for @rotationProgressCount.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String rotationProgressCount(int done, int total);

  /// No description provided for @rotationHint.
  ///
  /// In en, this message translates to:
  /// **'You can rotate your favorites as your wallpaper'**
  String get rotationHint;

  /// No description provided for @rotationHintAction.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get rotationHintAction;

  /// No description provided for @rotationFiltersNow.
  ///
  /// In en, this message translates to:
  /// **'Right now: {filters}'**
  String rotationFiltersNow(String filters);

  /// No description provided for @rotationFiltersNone.
  ///
  /// In en, this message translates to:
  /// **'Right now: all styles and colors'**
  String get rotationFiltersNone;

  /// No description provided for @rotationRowOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get rotationRowOff;

  /// No description provided for @rotationRowDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day · {count, plural, =1{1 background} other{{count} backgrounds}}'**
  String rotationRowDaily(int count);

  /// No description provided for @rotationRowOnUnlock.
  ///
  /// In en, this message translates to:
  /// **'Every unlock · {count, plural, =1{1 background} other{{count} backgrounds}}'**
  String rotationRowOnUnlock(int count);

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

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

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @aboutPastelia.
  ///
  /// In en, this message translates to:
  /// **'About Pastelia'**
  String get aboutPastelia;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'Pastel wallpapers, drawn on your device from a seed. Free, with no ads and no account.'**
  String get aboutDescription;

  /// No description provided for @aboutClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get aboutClose;

  /// No description provided for @settingsLicenses.
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get settingsLicenses;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get settingsPrivacy;

  /// No description provided for @settingsPrivacyDesc.
  ///
  /// In en, this message translates to:
  /// **'How Pastelia handles your data'**
  String get settingsPrivacyDesc;

  /// No description provided for @settingsDonate.
  ///
  /// In en, this message translates to:
  /// **'Buy me a coffee'**
  String get settingsDonate;

  /// No description provided for @settingsDonateDesc.
  ///
  /// In en, this message translates to:
  /// **'Voluntary donation'**
  String get settingsDonateDesc;

  /// No description provided for @settingsGithub.
  ///
  /// In en, this message translates to:
  /// **'Code on GitHub'**
  String get settingsGithub;

  /// No description provided for @settingsGithubDesc.
  ///
  /// In en, this message translates to:
  /// **'GPL-3.0'**
  String get settingsGithubDesc;

  /// No description provided for @linkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link.'**
  String get linkOpenFailed;

  /// No description provided for @settingsFootnote.
  ///
  /// In en, this message translates to:
  /// **'No ads, no account and no internet.'**
  String get settingsFootnote;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Pastel wallpapers, drawn on your device'**
  String get welcomeTitle;

  /// No description provided for @welcomeBrowseTitle.
  ///
  /// In en, this message translates to:
  /// **'Browse without end'**
  String get welcomeBrowseTitle;

  /// No description provided for @welcomeBrowseBody.
  ///
  /// In en, this message translates to:
  /// **'Explore 15 styles and discover wallpapers with different shapes, textures and palettes.'**
  String get welcomeBrowseBody;

  /// No description provided for @welcomeTweakTitle.
  ///
  /// In en, this message translates to:
  /// **'Tap one and adjust it'**
  String get welcomeTweakTitle;

  /// No description provided for @welcomeTweakBody.
  ///
  /// In en, this message translates to:
  /// **'Adjust softness, grain or amount, and create your own palette with Your colors.'**
  String get welcomeTweakBody;

  /// No description provided for @welcomeApplyTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply it or save it'**
  String get welcomeApplyTitle;

  /// No description provided for @welcomeApplyBody.
  ///
  /// In en, this message translates to:
  /// **'On home, lock or both. You can also save the image.'**
  String get welcomeApplyBody;

  /// No description provided for @welcomeApplyBodyIos.
  ///
  /// In en, this message translates to:
  /// **'Save it to Photos and set it from Settings.'**
  String get welcomeApplyBodyIos;

  /// No description provided for @welcomeNoPermissions.
  ///
  /// In en, this message translates to:
  /// **'You can explore without granting permissions, creating an account or going online.'**
  String get welcomeNoPermissions;

  /// No description provided for @welcomeStart.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get welcomeStart;

  /// No description provided for @openWallpaperButton.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openWallpaperButton;

  /// No description provided for @showWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Show wallpaper {style}, seed {seed}'**
  String showWallpaper(String style, int seed);

  /// No description provided for @galleryFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter: {filter}'**
  String galleryFilter(String filter);

  /// No description provided for @filterTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filterTitle;

  /// No description provided for @filterStyles.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get filterStyles;

  /// No description provided for @filterColors.
  ///
  /// In en, this message translates to:
  /// **'Color family'**
  String get filterColors;

  /// No description provided for @filterAllStyles.
  ///
  /// In en, this message translates to:
  /// **'All styles'**
  String get filterAllStyles;

  /// No description provided for @familyAll.
  ///
  /// In en, this message translates to:
  /// **'All colors'**
  String get familyAll;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterAllBut.
  ///
  /// In en, this message translates to:
  /// **'All but {count}'**
  String filterAllBut(int count);

  /// Filter button when filterAllBut or filterAllButStyle do not fit beside «Surprise me» on a narrow phone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{All but {count}}}'**
  String filterAllButShort(int count);

  /// No description provided for @filterAllButStyle.
  ///
  /// In en, this message translates to:
  /// **'All but {style}'**
  String filterAllButStyle(String style);

  /// No description provided for @filterHideStylesOne.
  ///
  /// In en, this message translates to:
  /// **'Styles I don\'t want to see: {style}'**
  String filterHideStylesOne(String style);

  /// No description provided for @filterHideStyles.
  ///
  /// In en, this message translates to:
  /// **'Styles I don\'t want to see'**
  String get filterHideStyles;

  /// No description provided for @filterHideStylesCount.
  ///
  /// In en, this message translates to:
  /// **'Styles I don\'t want to see: {count}'**
  String filterHideStylesCount(int count);

  /// No description provided for @filterHideStylesNeedsAll.
  ///
  /// In en, this message translates to:
  /// **'Styles I don\'t want to see. Choose All styles first.'**
  String get filterHideStylesNeedsAll;

  /// No description provided for @excludeTitle.
  ///
  /// In en, this message translates to:
  /// **'Styles to show'**
  String get excludeTitle;

  /// No description provided for @excludeHint.
  ///
  /// In en, this message translates to:
  /// **'Uncheck the styles you don\'t want to see in the gallery and in Surprise me. One always stays on.'**
  String get excludeHint;

  /// No description provided for @excludeHintRotation.
  ///
  /// In en, this message translates to:
  /// **'Uncheck the styles you don\'t want to see in the gallery, in Surprise me and in the Surprise rotation. Your favorites keep rotating. One always stays on.'**
  String get excludeHintRotation;

  /// No description provided for @excludeLastOne.
  ///
  /// In en, this message translates to:
  /// **'This one stays on: at least one style must be shown.'**
  String get excludeLastOne;

  /// No description provided for @excludeShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all styles'**
  String get excludeShowAll;

  /// No description provided for @wallpaperCaption.
  ///
  /// In en, this message translates to:
  /// **'{family} · Seed {seed}'**
  String wallpaperCaption(String family, int seed);

  /// No description provided for @nextWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Next wallpaper'**
  String get nextWallpaper;

  /// No description provided for @previousWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Previous wallpaper'**
  String get previousWallpaper;

  /// No description provided for @styleRecorte.
  ///
  /// In en, this message translates to:
  /// **'Cutout'**
  String get styleRecorte;

  /// No description provided for @styleModulo.
  ///
  /// In en, this message translates to:
  /// **'Module'**
  String get styleModulo;

  /// No description provided for @styleRelieve.
  ///
  /// In en, this message translates to:
  /// **'Relief'**
  String get styleRelieve;

  /// No description provided for @styleEsmerilado.
  ///
  /// In en, this message translates to:
  /// **'Frosted'**
  String get styleEsmerilado;

  /// No description provided for @styleTinta.
  ///
  /// In en, this message translates to:
  /// **'Ink'**
  String get styleTinta;

  /// No description provided for @styleSeda.
  ///
  /// In en, this message translates to:
  /// **'Silk'**
  String get styleSeda;

  /// No description provided for @styleCapas.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get styleCapas;

  /// No description provided for @styleDunas.
  ///
  /// In en, this message translates to:
  /// **'Dunes'**
  String get styleDunas;

  /// No description provided for @styleComposicion.
  ///
  /// In en, this message translates to:
  /// **'Composition'**
  String get styleComposicion;

  /// No description provided for @styleBloques.
  ///
  /// In en, this message translates to:
  /// **'Blocks'**
  String get styleBloques;

  /// No description provided for @styleOrganico.
  ///
  /// In en, this message translates to:
  /// **'Organic'**
  String get styleOrganico;

  /// No description provided for @styleCantos.
  ///
  /// In en, this message translates to:
  /// **'Pebbles'**
  String get styleCantos;

  /// No description provided for @stylePrisma.
  ///
  /// In en, this message translates to:
  /// **'Prism'**
  String get stylePrisma;

  /// No description provided for @styleTerrazo.
  ///
  /// In en, this message translates to:
  /// **'Terrazzo'**
  String get styleTerrazo;

  /// No description provided for @styleSoon.
  ///
  /// In en, this message translates to:
  /// **'Soon'**
  String get styleSoon;

  /// No description provided for @styleStripTitle.
  ///
  /// In en, this message translates to:
  /// **'Style · changes as you tap'**
  String get styleStripTitle;

  /// No description provided for @styleStripPosition.
  ///
  /// In en, this message translates to:
  /// **'{name} · {n} of {total}'**
  String styleStripPosition(String name, int n, int total);

  /// No description provided for @styleStripNote.
  ///
  /// In en, this message translates to:
  /// **'The palette and seed stay the same when you switch styles.'**
  String get styleStripNote;

  /// No description provided for @styleStripLabel.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper styles'**
  String get styleStripLabel;

  /// No description provided for @styleTab.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get styleTab;

  /// No description provided for @applyHome.
  ///
  /// In en, this message translates to:
  /// **'Apply to home'**
  String get applyHome;

  /// No description provided for @applyLock.
  ///
  /// In en, this message translates to:
  /// **'Apply to lock'**
  String get applyLock;

  /// No description provided for @applyBoth.
  ///
  /// In en, this message translates to:
  /// **'Apply to both'**
  String get applyBoth;

  /// No description provided for @wallpaperLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'This wallpaper couldn\'t be drawn.'**
  String get wallpaperLoadFailed;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @yourColors.
  ///
  /// In en, this message translates to:
  /// **'Your colors'**
  String get yourColors;

  /// No description provided for @colorsHeading.
  ///
  /// In en, this message translates to:
  /// **'From 1 to 4 colors'**
  String get colorsHeading;

  /// No description provided for @colorsCount.
  ///
  /// In en, this message translates to:
  /// **'{n} of {total}'**
  String colorsCount(int n, int total);

  /// No description provided for @colorsPreviewTag.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Preview · 1 color} other{Preview · {n} colors}}'**
  String colorsPreviewTag(int n);

  /// No description provided for @colorSlotLabel.
  ///
  /// In en, this message translates to:
  /// **'Color {index}: {hex}, pastel {pastel}'**
  String colorSlotLabel(int index, String hex, String pastel);

  /// No description provided for @addColor.
  ///
  /// In en, this message translates to:
  /// **'Add a color'**
  String get addColor;

  /// No description provided for @removeColor.
  ///
  /// In en, this message translates to:
  /// **'Remove color {index}'**
  String removeColor(int index);

  /// No description provided for @removeColorShort.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeColorShort;

  /// No description provided for @colorFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Color {index} · HEX or RGB code'**
  String colorFieldLabel(int index);

  /// No description provided for @colorFieldHelp.
  ///
  /// In en, this message translates to:
  /// **'Also works in RGB: {rgb}'**
  String colorFieldHelp(String rgb);

  /// No description provided for @colorFieldError.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a color. Try #D56AA4 or 213, 106, 164.'**
  String get colorFieldError;

  /// No description provided for @pickOnWheel.
  ///
  /// In en, this message translates to:
  /// **'Pick on the color wheel'**
  String get pickOnWheel;

  /// No description provided for @fromPhoto.
  ///
  /// In en, this message translates to:
  /// **'From a photo'**
  String get fromPhoto;

  /// No description provided for @fromPhotoHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose one of your photos and pick up to 4 colors. If you pick more than one, they replace your palette. No permissions needed.'**
  String get fromPhotoHelp;

  /// No description provided for @photoFailed.
  ///
  /// In en, this message translates to:
  /// **'That photo couldn\'t be opened. If it\'s stored in the cloud, check your connection or pick another.'**
  String get photoFailed;

  /// No description provided for @photoInCloud.
  ///
  /// In en, this message translates to:
  /// **'That photo is in iCloud and couldn\'t be downloaded. Check your connection or pick another.'**
  String get photoInCloud;

  /// No description provided for @pairYours.
  ///
  /// In en, this message translates to:
  /// **'Your color'**
  String get pairYours;

  /// No description provided for @pairPastel.
  ///
  /// In en, this message translates to:
  /// **'Its pastel'**
  String get pairPastel;

  /// No description provided for @pastelLess.
  ///
  /// In en, this message translates to:
  /// **'Less pastel'**
  String get pastelLess;

  /// No description provided for @pastelMore.
  ///
  /// In en, this message translates to:
  /// **'More pastel'**
  String get pastelMore;

  /// No description provided for @pastelLevelLabel.
  ///
  /// In en, this message translates to:
  /// **'Pastel level of color {index}'**
  String pastelLevelLabel(int index);

  /// No description provided for @useColors.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Use this color} other{Use these {n} colors}}'**
  String useColors(int n);

  /// No description provided for @wheelTitle.
  ///
  /// In en, this message translates to:
  /// **'Color wheel'**
  String get wheelTitle;

  /// No description provided for @wheelLabel.
  ///
  /// In en, this message translates to:
  /// **'Color wheel. Drag to choose hue and intensity.'**
  String get wheelLabel;

  /// No description provided for @wheelLightness.
  ///
  /// In en, this message translates to:
  /// **'Lightness'**
  String get wheelLightness;

  /// No description provided for @wheelUse.
  ///
  /// In en, this message translates to:
  /// **'Use this color'**
  String get wheelUse;

  /// No description provided for @photoTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick your colors'**
  String get photoTitle;

  /// No description provided for @photoHint.
  ///
  /// In en, this message translates to:
  /// **'Tap or drag over your photo, then add the color.'**
  String get photoHint;

  /// No description provided for @photoHintSwatches.
  ///
  /// In en, this message translates to:
  /// **'Tap the photo and add the color, or choose a swatch.'**
  String get photoHintSwatches;

  /// No description provided for @photoPaletteTitle.
  ///
  /// In en, this message translates to:
  /// **'Your palette'**
  String get photoPaletteTitle;

  /// No description provided for @photoPaletteRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove color {index}: {name}, {hex}'**
  String photoPaletteRemove(int index, String name, String hex);

  /// No description provided for @photoAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get photoAdd;

  /// No description provided for @photoAddLabel.
  ///
  /// In en, this message translates to:
  /// **'Add this color to your palette'**
  String get photoAddLabel;

  /// No description provided for @photoAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get photoAdded;

  /// No description provided for @photoPaletteFull.
  ///
  /// In en, this message translates to:
  /// **'Your palette is full. Tap one of its colors to remove it.'**
  String get photoPaletteFull;

  /// No description provided for @photoDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard these colors?'**
  String get photoDiscardTitle;

  /// No description provided for @photoDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'You picked colors from this photo and haven\'t used them yet.'**
  String get photoDiscardBody;

  /// No description provided for @photoDiscardKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep picking'**
  String get photoDiscardKeep;

  /// No description provided for @photoDiscardConfirm.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get photoDiscardConfirm;

  /// No description provided for @photoSwatchesTitle.
  ///
  /// In en, this message translates to:
  /// **'Colors in your photo'**
  String get photoSwatchesTitle;

  /// No description provided for @photoSwatchLabel.
  ///
  /// In en, this message translates to:
  /// **'Swatch {index} of {count}: {name}, {hex}'**
  String photoSwatchLabel(int index, int count, String name, String hex);

  /// No description provided for @photoPickedLabel.
  ///
  /// In en, this message translates to:
  /// **'Chosen color: {name}, {hex}'**
  String photoPickedLabel(String name, String hex);

  /// No description provided for @colorNameWhite.
  ///
  /// In en, this message translates to:
  /// **'white'**
  String get colorNameWhite;

  /// No description provided for @colorNameBlack.
  ///
  /// In en, this message translates to:
  /// **'black'**
  String get colorNameBlack;

  /// No description provided for @colorNameGray.
  ///
  /// In en, this message translates to:
  /// **'gray'**
  String get colorNameGray;

  /// No description provided for @colorNamePink.
  ///
  /// In en, this message translates to:
  /// **'pink'**
  String get colorNamePink;

  /// No description provided for @colorNameRed.
  ///
  /// In en, this message translates to:
  /// **'red'**
  String get colorNameRed;

  /// No description provided for @colorNameOrange.
  ///
  /// In en, this message translates to:
  /// **'orange'**
  String get colorNameOrange;

  /// No description provided for @colorNameBrown.
  ///
  /// In en, this message translates to:
  /// **'brown'**
  String get colorNameBrown;

  /// No description provided for @colorNameYellow.
  ///
  /// In en, this message translates to:
  /// **'yellow'**
  String get colorNameYellow;

  /// No description provided for @colorNameGreen.
  ///
  /// In en, this message translates to:
  /// **'green'**
  String get colorNameGreen;

  /// No description provided for @colorNameTurquoise.
  ///
  /// In en, this message translates to:
  /// **'turquoise'**
  String get colorNameTurquoise;

  /// No description provided for @colorNameBlue.
  ///
  /// In en, this message translates to:
  /// **'blue'**
  String get colorNameBlue;

  /// No description provided for @colorNameViolet.
  ///
  /// In en, this message translates to:
  /// **'violet'**
  String get colorNameViolet;

  /// No description provided for @colorNameMagenta.
  ///
  /// In en, this message translates to:
  /// **'magenta'**
  String get colorNameMagenta;

  /// No description provided for @colorNameLight.
  ///
  /// In en, this message translates to:
  /// **'light {name}'**
  String colorNameLight(String name);

  /// No description provided for @colorNameDark.
  ///
  /// In en, this message translates to:
  /// **'dark {name}'**
  String colorNameDark(String name);

  /// No description provided for @photoImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Your photo. Tap to pick a color.'**
  String get photoImageLabel;

  /// No description provided for @photoUsePalette.
  ///
  /// In en, this message translates to:
  /// **'Use this palette'**
  String get photoUsePalette;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @suggestionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get suggestionsTitle;

  /// No description provided for @suggestionsOpen.
  ///
  /// In en, this message translates to:
  /// **'Palette ideas'**
  String get suggestionsOpen;

  /// No description provided for @suggestionsFrom.
  ///
  /// In en, this message translates to:
  /// **'From your color'**
  String get suggestionsFrom;

  /// No description provided for @suggestionsChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get suggestionsChange;

  /// No description provided for @suggestionsOrder.
  ///
  /// In en, this message translates to:
  /// **'From more to less pastel'**
  String get suggestionsOrder;

  /// No description provided for @suggestionsPreviewTag.
  ///
  /// In en, this message translates to:
  /// **'Preview · {name}'**
  String suggestionsPreviewTag(String name);

  /// No description provided for @harmonyMono.
  ///
  /// In en, this message translates to:
  /// **'One hue'**
  String get harmonyMono;

  /// No description provided for @harmonyMonoDesc.
  ///
  /// In en, this message translates to:
  /// **'Your color, from more to less light'**
  String get harmonyMonoDesc;

  /// No description provided for @harmonyNeighbors.
  ///
  /// In en, this message translates to:
  /// **'Neighbors'**
  String get harmonyNeighbors;

  /// No description provided for @harmonyNeighborsDesc.
  ///
  /// In en, this message translates to:
  /// **'Your color with the hues next to it'**
  String get harmonyNeighborsDesc;

  /// No description provided for @harmonySoftOpposite.
  ///
  /// In en, this message translates to:
  /// **'Soft opposite'**
  String get harmonySoftOpposite;

  /// No description provided for @harmonySoftOppositeDesc.
  ///
  /// In en, this message translates to:
  /// **'Your color and a muted opposite'**
  String get harmonySoftOppositeDesc;

  /// No description provided for @harmonyTrio.
  ///
  /// In en, this message translates to:
  /// **'Trio'**
  String get harmonyTrio;

  /// No description provided for @harmonyTrioDesc.
  ///
  /// In en, this message translates to:
  /// **'Three hues, evenly spaced'**
  String get harmonyTrioDesc;

  /// No description provided for @harmonyQuartet.
  ///
  /// In en, this message translates to:
  /// **'Quartet'**
  String get harmonyQuartet;

  /// No description provided for @harmonyQuartetDesc.
  ///
  /// In en, this message translates to:
  /// **'Four hues, the liveliest'**
  String get harmonyQuartetDesc;

  /// No description provided for @useSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Use the {name} palette'**
  String useSuggestion(String name);

  /// No description provided for @useShort.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get useShort;

  /// No description provided for @swatchesLabel.
  ///
  /// In en, this message translates to:
  /// **'Swatches: {list}'**
  String swatchesLabel(String list);

  /// No description provided for @openWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Open wallpaper {style}, seed {seed}'**
  String openWallpaper(String style, int seed);

  /// No description provided for @settingsBackupSection.
  ///
  /// In en, this message translates to:
  /// **'Favorites and recipes'**
  String get settingsBackupSection;

  /// No description provided for @backupExport.
  ///
  /// In en, this message translates to:
  /// **'Export favorites'**
  String get backupExport;

  /// No description provided for @backupExportDesc.
  ///
  /// In en, this message translates to:
  /// **'Save a copy in a file'**
  String get backupExportDesc;

  /// No description provided for @backupExportEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to export yet: heart a wallpaper first'**
  String get backupExportEmpty;

  /// No description provided for @backupImport.
  ///
  /// In en, this message translates to:
  /// **'Import favorites'**
  String get backupImport;

  /// No description provided for @backupImportDesc.
  ///
  /// In en, this message translates to:
  /// **'Bring back favorites from a backup file'**
  String get backupImportDesc;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved.'**
  String get backupSaved;

  /// No description provided for @backupSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The backup couldn\'t be saved. Try again.'**
  String get backupSaveFailed;

  /// No description provided for @backupReadFailed.
  ///
  /// In en, this message translates to:
  /// **'The file couldn\'t be read. Try again.'**
  String get backupReadFailed;

  /// No description provided for @backupPickerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The file picker isn\'t available right now. Try again in a moment.'**
  String get backupPickerUnavailable;

  /// No description provided for @backupInvalid.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a Pastelia favorites backup, so nothing was changed.'**
  String get backupInvalid;

  /// No description provided for @backupTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is too big to be a favorites backup, so nothing was changed.'**
  String get backupTooLarge;

  /// No description provided for @backupExportTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Your favorites backup exceeds the 2 MiB limit and couldn\'t be saved.'**
  String get backupExportTooLarge;

  /// No description provided for @backupImportEmpty.
  ///
  /// In en, this message translates to:
  /// **'That backup has no favorites.'**
  String get backupImportEmpty;

  /// No description provided for @backupImportAdded.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 favorite restored.} other{{n} favorites restored.}}'**
  String backupImportAdded(int n);

  /// No description provided for @backupImportDuplicates.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 duplicate skipped.} other{{n} duplicates skipped.}}'**
  String backupImportDuplicates(int n);

  /// No description provided for @backupImportNewer.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 comes from a newer version of Pastelia: it\'s kept and will show up after you update.} other{{n} come from a newer version of Pastelia: they\'re kept and will show up after you update.}}'**
  String backupImportNewer(int n);

  /// No description provided for @rateApp.
  ///
  /// In en, this message translates to:
  /// **'Rate Pastelia'**
  String get rateApp;

  /// No description provided for @rateAppDesc.
  ///
  /// In en, this message translates to:
  /// **'Opens its page in the store'**
  String get rateAppDesc;

  /// No description provided for @openRecipe.
  ///
  /// In en, this message translates to:
  /// **'Open a recipe'**
  String get openRecipe;

  /// No description provided for @openRecipeDesc.
  ///
  /// In en, this message translates to:
  /// **'Paste the code of a wallpaper'**
  String get openRecipeDesc;

  /// No description provided for @openRecipeBody.
  ///
  /// In en, this message translates to:
  /// **'Paste the code you copied from Pastelia. It brings back the style, version, colors and adjustments.'**
  String get openRecipeBody;

  /// No description provided for @recipeCodeField.
  ///
  /// In en, this message translates to:
  /// **'Recipe code'**
  String get recipeCodeField;

  /// No description provided for @recipeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Paste a code first.'**
  String get recipeEmpty;

  /// No description provided for @recipeInvalid.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a valid recipe. Copy the whole code again.'**
  String get recipeInvalid;

  /// No description provided for @recipeNewer.
  ///
  /// In en, this message translates to:
  /// **'This recipe comes from a newer version of Pastelia. Update the app to open it.'**
  String get recipeNewer;

  /// No description provided for @copyRecipe.
  ///
  /// In en, this message translates to:
  /// **'Copy recipe'**
  String get copyRecipe;

  /// No description provided for @recipeCopied.
  ///
  /// In en, this message translates to:
  /// **'Recipe copied. Paste it wherever you want to keep it; Settings › Open a recipe brings it back.'**
  String get recipeCopied;

  /// No description provided for @recipeCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'The recipe couldn\'t be copied.'**
  String get recipeCopyFailed;

  /// No description provided for @backToPrevious.
  ///
  /// In en, this message translates to:
  /// **'Back to the previous one'**
  String get backToPrevious;

  /// No description provided for @keepColors.
  ///
  /// In en, this message translates to:
  /// **'Keep these colors'**
  String get keepColors;

  /// No description provided for @keepColorsOnHint.
  ///
  /// In en, this message translates to:
  /// **'On. Another version changes only the composition.'**
  String get keepColorsOnHint;

  /// No description provided for @keepColorsOffHint.
  ///
  /// In en, this message translates to:
  /// **'Off. Another version also changes the colors.'**
  String get keepColorsOffHint;

  /// No description provided for @previewToneLight.
  ///
  /// In en, this message translates to:
  /// **'Clock and icons light'**
  String get previewToneLight;

  /// No description provided for @recipeHintVersion.
  ///
  /// In en, this message translates to:
  /// **'version {n}'**
  String recipeHintVersion(int n);

  /// No description provided for @recipeHintOwnColors.
  ///
  /// In en, this message translates to:
  /// **'own colors'**
  String get recipeHintOwnColors;

  /// No description provided for @recipeHintAdjusted.
  ///
  /// In en, this message translates to:
  /// **'adjusted'**
  String get recipeHintAdjusted;

  /// No description provided for @favoritePosition.
  ///
  /// In en, this message translates to:
  /// **'{position} of {total}'**
  String favoritePosition(int position, int total);

  /// No description provided for @openWallpaperAmong.
  ///
  /// In en, this message translates to:
  /// **'Open wallpaper {style}, seed {seed}, {detail}'**
  String openWallpaperAmong(String style, int seed, String detail);

  /// No description provided for @removeFromFavoritesAmong.
  ///
  /// In en, this message translates to:
  /// **'Remove wallpaper {style}, seed {seed}, {detail}, from favorites'**
  String removeFromFavoritesAmong(String style, int seed, String detail);

  /// No description provided for @allStylesAction.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get allStylesAction;

  /// No description provided for @allStylesActionLabel.
  ///
  /// In en, this message translates to:
  /// **'See all styles with these colors'**
  String get allStylesActionLabel;

  /// No description provided for @allStylesTitle.
  ///
  /// In en, this message translates to:
  /// **'All styles'**
  String get allStylesTitle;

  /// No description provided for @allStylesColors.
  ///
  /// In en, this message translates to:
  /// **'With these colors'**
  String get allStylesColors;

  /// No description provided for @allStylesNote.
  ///
  /// In en, this message translates to:
  /// **'Tap one to go back to the wallpaper in that style. The colors and the seed stay the same.'**
  String get allStylesNote;

  /// No description provided for @backToOriginal.
  ///
  /// In en, this message translates to:
  /// **'Back to the original'**
  String get backToOriginal;

  /// No description provided for @backToOriginalHint.
  ///
  /// In en, this message translates to:
  /// **'Brings back the wallpaper as it was when you opened it, with its style, colors and adjustments.'**
  String get backToOriginalHint;

  /// No description provided for @galleryColorsHint.
  ///
  /// In en, this message translates to:
  /// **'Change this wallpaper\'s colors'**
  String get galleryColorsHint;

  /// No description provided for @galleryToStart.
  ///
  /// In en, this message translates to:
  /// **'Back to the start'**
  String get galleryToStart;
}

class _AppL10nDelegate extends LocalizationsDelegate<AppL10n> {
  const _AppL10nDelegate();

  @override
  Future<AppL10n> load(Locale locale) {
    return SynchronousFuture<AppL10n>(lookupAppL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppL10nDelegate old) => false;
}

AppL10n lookupAppL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppL10nEn();
    case 'es':
      return AppL10nEs();
  }

  throw FlutterError(
    'AppL10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
