// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Pastelia';

  @override
  String get back => 'Back';

  @override
  String get done => 'Done';

  @override
  String get surpriseMe => 'Surprise me';

  @override
  String get favoritesTooltip => 'Favorites';

  @override
  String get settingsTooltip => 'Settings';

  @override
  String get styleMalla => 'Mesh';

  @override
  String styleComingSoon(String style) {
    return '$style, coming soon';
  }

  @override
  String get wallpaperStylePending => 'This style is coming soon.';

  @override
  String get familyLilac => 'Lilac';

  @override
  String get familyPink => 'Pink';

  @override
  String get familyPeach => 'Peach';

  @override
  String get familySand => 'Butter';

  @override
  String get familyMint => 'Mint';

  @override
  String get familyAqua => 'Blue';

  @override
  String get familyNeutral => 'Neutral';

  @override
  String get familyTerrosa => 'Earthy';

  @override
  String get previewToggle => 'Clock and icons preview';

  @override
  String get hideCard => 'Put the card aside';

  @override
  String get showCard => 'Bring the card back';

  @override
  String get addFavorite => 'Add to favorites';

  @override
  String get removeFavorite => 'Remove from favorites';

  @override
  String get favoriteRemoved => 'Removed from favorites';

  @override
  String get undo => 'Undo';

  @override
  String get favoriteUpdateFailed => 'Favorites can\'t be saved right now.';

  @override
  String seedLabel(int seed) {
    return 'Seed $seed';
  }

  @override
  String seedVersionLabel(int seed, int version) {
    return 'Seed $seed · version $version';
  }

  @override
  String get anotherVersion => 'Another version';

  @override
  String get retouch => 'Adjust';

  @override
  String get saveImage => 'Save image';

  @override
  String get applyTo => 'Apply to';

  @override
  String get targetHome => 'Home';

  @override
  String get targetLock => 'Lock';

  @override
  String get targetBoth => 'Both';

  @override
  String get applying => 'Applying…';

  @override
  String get saveToPhotos => 'Save to Photos';

  @override
  String get savingToPhotos => 'Saving…';

  @override
  String get appliedHome => 'Applied to the home screen.';

  @override
  String get appliedLock => 'Applied to the lock screen.';

  @override
  String get appliedBoth => 'Applied to the home and lock screens.';

  @override
  String get appliedNotRecorded =>
      'Applied, but Pastelia couldn\'t note it down, so the status may be out of date.';

  @override
  String get imageSaved => 'Image saved to your gallery.';

  @override
  String get noMoreVersions => 'This wallpaper has no more valid versions.';

  @override
  String get errorDenied =>
      'Pastelia doesn\'t have permission to do that. Check the permissions in your device settings.';

  @override
  String get errorIo =>
      'The image couldn\'t be written. Check that your device has free space.';

  @override
  String get errorUnsupported => 'Your device doesn\'t support this action.';

  @override
  String get errorUnavailable =>
      'This feature isn\'t available on this device.';

  @override
  String get errorUnknown => 'Something went wrong. Try again.';

  @override
  String get softness => 'Softness';

  @override
  String get grain => 'Grain';

  @override
  String get amount => 'Amount';

  @override
  String get reset => 'Reset';

  @override
  String get sampleCamera => 'Camera';

  @override
  String get sampleMessages => 'Messages';

  @override
  String get samplePhone => 'Phone';

  @override
  String get samplePhotos => 'Photos';

  @override
  String get savedTitle => 'Saved to Photos';

  @override
  String get savedSubtitle => 'Now set it as your wallpaper from Settings.';

  @override
  String get savedStep1 => 'Open **Settings** on iOS and go to **Wallpaper**.';

  @override
  String get savedStep2 => 'Tap **Add New Wallpaper** and choose **Photos**.';

  @override
  String get savedStep3 => 'Pick this image and tap **Add**.';

  @override
  String get favoritesTitle => 'Favorites';

  @override
  String get favoritesNote => 'Pastelia saves your favorites on your device.';

  @override
  String get favoritesEmptyTitle => 'No favorites yet';

  @override
  String get favoritesEmptyBody =>
      'Tap the heart on any wallpaper to keep it here. It\'s saved as a recipe, so it takes almost no space.';

  @override
  String get goToGallery => 'Go to the gallery';

  @override
  String get favoritesEdit => 'Edit';

  @override
  String get favoritesReorderHint =>
      'Press and hold a wallpaper, then drag it to reorder.';

  @override
  String removeFromFavorites(String style, int seed) {
    return 'Remove wallpaper $style, seed $seed, from favorites';
  }

  @override
  String get moveEarlier => 'Move earlier';

  @override
  String get moveLater => 'Move later';

  @override
  String get favoritesRecovered =>
      'The favorites file was damaged, so Pastelia started a new list. The original is kept on this device.';

  @override
  String get storageReadOnly =>
      'Pastelia can\'t save data on this device right now. You can still look around.';

  @override
  String get rotationTitle => 'Rotation';

  @override
  String get rotationIntroTitle => 'A wallpaper that changes by itself';

  @override
  String get rotationIntroBody =>
      'It is an animated wallpaper for Android: it moves from one background to the next with a soft fade.';

  @override
  String get rotationStep1 =>
      'Choose below when it changes and where the backgrounds come from.';

  @override
  String get rotationStep2 =>
      'Set Pastelia\'s animated wallpaper from your phone\'s wallpaper settings.';

  @override
  String get rotationSetWallpaper => 'Set the animated wallpaper';

  @override
  String get rotationPreparing => 'Preparing your first backgrounds…';

  @override
  String get rotationPickerFailed => 'Could not open the wallpaper picker';

  @override
  String get rotationStateOff => 'Rotation is off';

  @override
  String get rotationStateOffBody => 'Choose when it changes to turn it on.';

  @override
  String get rotationStateOn => 'Rotation is on';

  @override
  String get rotationStateOnlyHome =>
      'Only on the Home screen. The Lock screen keeps its own wallpaper.';

  @override
  String get rotationStateOnlyLock =>
      'Only on the Lock screen. The Home screen keeps its own wallpaper.';

  @override
  String get backupFileBaseName => 'pastelia-favorites';

  @override
  String rotationStateOnBody(String frequency, String summary) {
    return '$frequency · $summary';
  }

  @override
  String get rotationStatePending => 'The animated wallpaper is not set yet';

  @override
  String rotationStatePendingBody(String frequency) {
    return '$frequency. Your phone still has another wallpaper, so nothing will change until you set Pastelia\'s animated wallpaper.';
  }

  @override
  String get rotationStateChecking => 'Checking your wallpaper';

  @override
  String get rotationStateCheckingBody =>
      'Looking for Pastelia\'s animated wallpaper on your phone.';

  @override
  String get rotationStateUnknown => 'Couldn’t confirm your wallpaper';

  @override
  String get rotationStateUnknownBody =>
      'Check your Home and Lock screens to see if Pastelia’s animated wallpaper is still set. If it isn’t, choose it again.';

  @override
  String rotationCountFavorites(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count backgrounds from your favorites',
      one: '1 background from your favorites',
    );
    return '$_temp0';
  }

  @override
  String rotationCountFavoritesPadded(int count) {
    return 'Up to $count backgrounds: your favorites and other versions of them';
  }

  @override
  String rotationCountSurprise(int count) {
    return '$count new backgrounds from Surprise';
  }

  @override
  String rotationCountNoFavorites(int count) {
    return '$count new backgrounds from Surprise, since you have no favorites yet';
  }

  @override
  String get rotationChange => 'When it changes';

  @override
  String get rotationNever => 'Never';

  @override
  String get rotationNeverDesc => 'The wallpaper stays as it is.';

  @override
  String get rotationDaily => 'Every day';

  @override
  String get rotationDailyDesc => 'A different one each day.';

  @override
  String get rotationOnUnlock => 'Every unlock';

  @override
  String get rotationOnUnlockDesc =>
      'A new one each time you unlock your phone.';

  @override
  String get rotationSource => 'Where the backgrounds come from';

  @override
  String get rotationSourceFavorites => 'My favorites';

  @override
  String get rotationSourceFavoritesDesc =>
      'Your favorites, in a loop. With 1 or 2, it adds other versions of them, if there are any, up to 3. With none, it uses Surprise.';

  @override
  String get rotationSourceSurprise => 'Surprise with your filters';

  @override
  String rotationSourceSurpriseDesc(int count) {
    return '$count new backgrounds from the gallery, using the style and color filters you set there.';
  }

  @override
  String get rotationCountTitle => 'Number of backgrounds';

  @override
  String rotationCountValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count backgrounds',
      one: '1 background',
    );
    return '$_temp0';
  }

  @override
  String get rotationCountHint =>
      'More backgrounds give more variety, but they take longer to make and use more space.';

  @override
  String get rotationCountNoFavoritesNote =>
      'Used while you have no favorites.';

  @override
  String get rotationGenerateTitle => 'Backgrounds';

  @override
  String get rotationGenerate => 'Generate new backgrounds';

  @override
  String get rotationGenerateDesc =>
      'Replaces every background made so far with a new set.';

  @override
  String get rotationGenerateNeedsRotation =>
      'Choose when it changes to generate backgrounds.';

  @override
  String get rotationGenerateConfirmTitle => 'Generate new backgrounds?';

  @override
  String get rotationGenerateConfirmBody =>
      'Every background made so far will be discarded and a new set will be made. It can take a little while.';

  @override
  String get rotationGenerateConfirm => 'Generate';

  @override
  String get rotationRenewVersions => 'Refresh the extra versions';

  @override
  String get rotationRenewDesc =>
      'Your favorites stay as they are. Only the extra versions that fill out the rotation change.';

  @override
  String get rotationRenewConfirmTitle => 'Refresh the extra versions?';

  @override
  String get rotationRenewConfirmBody =>
      'Your favorites won\'t change. New versions will be created. This may take a moment.';

  @override
  String get rotationRenewConfirm => 'Refresh';

  @override
  String get rotationNothingToRenew =>
      'Rotation uses your favorites exactly as they are, so there is nothing new to generate.';

  @override
  String get rotationNothingToRenewHint =>
      'Edit your favorites or choose Surprise to change the backgrounds.';

  @override
  String get rotationEditFavorites => 'Change favorites';

  @override
  String get rotationRecentTitle => 'Recent';

  @override
  String get rotationRecentDesc =>
      'The latest backgrounds your phone showed, newest first. Tap one to save it, tweak it or set it.';

  @override
  String rotationRecentOpenFavorite(String style, int seed) {
    return 'Open wallpaper $style, seed $seed, already in your favorites';
  }

  @override
  String rotationRecentOpenFavoriteAmong(
    String style,
    int seed,
    String detail,
  ) {
    return 'Open wallpaper $style, seed $seed, $detail, already in your favorites';
  }

  @override
  String get rotationRegenerateFailed =>
      'Couldn\'t make the new backgrounds. Try again in a moment.';

  @override
  String get rotationProgressTitle => 'Making your backgrounds';

  @override
  String rotationProgressCount(int done, int total) {
    return '$done of $total';
  }

  @override
  String get rotationHint => 'You can rotate your favorites as your wallpaper';

  @override
  String get rotationHintAction => 'Set up';

  @override
  String rotationFiltersNow(String filters) {
    return 'Right now: $filters';
  }

  @override
  String get rotationFiltersNone => 'Right now: all styles and colors';

  @override
  String get rotationRowOff => 'Off';

  @override
  String rotationRowDaily(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count backgrounds',
      one: '1 background',
    );
    return 'Every day · $_temp0';
  }

  @override
  String rotationRowOnUnlock(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count backgrounds',
      one: '1 background',
    );
    return 'Every unlock · $_temp0';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'System';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'English';

  @override
  String get settingsAbout => 'About';

  @override
  String get aboutPastelia => 'About Pastelia';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get aboutDescription =>
      'Pastel wallpapers, drawn on your device from a seed. Free, with no ads and no account.';

  @override
  String get aboutClose => 'Close';

  @override
  String get settingsLicenses => 'Licenses';

  @override
  String get settingsPrivacy => 'Privacy policy';

  @override
  String get settingsPrivacyDesc => 'How Pastelia handles your data';

  @override
  String get settingsDonate => 'Buy me a coffee';

  @override
  String get settingsDonateDesc => 'Voluntary donation';

  @override
  String get settingsGithub => 'Code on GitHub';

  @override
  String get settingsGithubDesc => 'GPL-3.0';

  @override
  String get linkOpenFailed => 'Couldn\'t open the link.';

  @override
  String get settingsFootnote => 'No ads, no account and no internet.';

  @override
  String get welcomeTitle => 'Pastel wallpapers, drawn on your device';

  @override
  String get welcomeBrowseTitle => 'Browse without end';

  @override
  String get welcomeBrowseBody =>
      'Explore 15 styles and discover wallpapers with different shapes, textures and palettes.';

  @override
  String get welcomeTweakTitle => 'Tap one and adjust it';

  @override
  String get welcomeTweakBody =>
      'Adjust softness, grain or amount, and create your own palette with Your colors.';

  @override
  String get welcomeApplyTitle => 'Apply it or save it';

  @override
  String get welcomeApplyBody =>
      'On home, lock or both. You can also save the image.';

  @override
  String get welcomeApplyBodyIos =>
      'Save it to Photos and set it from Settings.';

  @override
  String get welcomeNoPermissions =>
      'You can explore without granting permissions, creating an account or going online.';

  @override
  String get welcomeStart => 'Get started';

  @override
  String get openWallpaperButton => 'Open';

  @override
  String showWallpaper(String style, int seed) {
    return 'Show wallpaper $style, seed $seed';
  }

  @override
  String galleryFilter(String filter) {
    return 'Filter: $filter';
  }

  @override
  String get filterTitle => 'Filter';

  @override
  String get filterStyles => 'Style';

  @override
  String get filterColors => 'Color family';

  @override
  String get filterAllStyles => 'All styles';

  @override
  String get familyAll => 'All colors';

  @override
  String get filterAll => 'All';

  @override
  String filterAllBut(int count) {
    return 'All but $count';
  }

  @override
  String filterAllButShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'All but $count',
    );
    return '$_temp0';
  }

  @override
  String filterAllButStyle(String style) {
    return 'All but $style';
  }

  @override
  String filterHideStylesOne(String style) {
    return 'Styles I don\'t want to see: $style';
  }

  @override
  String get filterHideStyles => 'Styles I don\'t want to see';

  @override
  String filterHideStylesCount(int count) {
    return 'Styles I don\'t want to see: $count';
  }

  @override
  String get filterHideStylesNeedsAll =>
      'Styles I don\'t want to see. Choose All styles first.';

  @override
  String get excludeTitle => 'Styles to show';

  @override
  String get excludeHint =>
      'Uncheck the styles you don\'t want to see in the gallery and in Surprise me. One always stays on.';

  @override
  String get excludeHintRotation =>
      'Uncheck the styles you don\'t want to see in the gallery, in Surprise me and in the Surprise rotation. Your favorites keep rotating. One always stays on.';

  @override
  String get excludeLastOne =>
      'This one stays on: at least one style must be shown.';

  @override
  String get excludeShowAll => 'Show all styles';

  @override
  String wallpaperCaption(String family, int seed) {
    return '$family · Seed $seed';
  }

  @override
  String get nextWallpaper => 'Next wallpaper';

  @override
  String get previousWallpaper => 'Previous wallpaper';

  @override
  String get styleRecorte => 'Cutout';

  @override
  String get styleModulo => 'Module';

  @override
  String get styleRelieve => 'Relief';

  @override
  String get styleEsmerilado => 'Frosted';

  @override
  String get styleTinta => 'Ink';

  @override
  String get styleSeda => 'Silk';

  @override
  String get styleCapas => 'Layers';

  @override
  String get styleDunas => 'Dunes';

  @override
  String get styleComposicion => 'Composition';

  @override
  String get styleBloques => 'Blocks';

  @override
  String get styleOrganico => 'Organic';

  @override
  String get styleCantos => 'Pebbles';

  @override
  String get stylePrisma => 'Prism';

  @override
  String get styleTerrazo => 'Terrazzo';

  @override
  String get styleSoon => 'Soon';

  @override
  String get styleStripTitle => 'Style · changes as you tap';

  @override
  String styleStripPosition(String name, int n, int total) {
    return '$name · $n of $total';
  }

  @override
  String get styleStripNote =>
      'The palette and seed stay the same when you switch styles.';

  @override
  String get styleStripLabel => 'Wallpaper styles';

  @override
  String get styleTab => 'Style';

  @override
  String get applyHome => 'Apply to home';

  @override
  String get applyLock => 'Apply to lock';

  @override
  String get applyBoth => 'Apply to both';

  @override
  String get wallpaperLoadFailed => 'This wallpaper couldn\'t be drawn.';

  @override
  String get retry => 'Try again';

  @override
  String get yourColors => 'Your colors';

  @override
  String get colorsHeading => 'From 1 to 4 colors';

  @override
  String colorsCount(int n, int total) {
    return '$n of $total';
  }

  @override
  String colorsPreviewTag(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Preview · $n colors',
      one: 'Preview · 1 color',
    );
    return '$_temp0';
  }

  @override
  String colorSlotLabel(int index, String hex, String pastel) {
    return 'Color $index: $hex, pastel $pastel';
  }

  @override
  String get addColor => 'Add a color';

  @override
  String removeColor(int index) {
    return 'Remove color $index';
  }

  @override
  String get removeColorShort => 'Remove';

  @override
  String colorFieldLabel(int index) {
    return 'Color $index · HEX or RGB code';
  }

  @override
  String colorFieldHelp(String rgb) {
    return 'Also works in RGB: $rgb';
  }

  @override
  String get colorFieldError =>
      'That isn\'t a color. Try #D56AA4 or 213, 106, 164.';

  @override
  String get pickOnWheel => 'Pick on the color wheel';

  @override
  String get fromPhoto => 'From a photo';

  @override
  String get fromPhotoHelp =>
      'Choose one of your photos and pick up to 4 colors. If you pick more than one, they replace your palette. No permissions needed.';

  @override
  String get photoFailed =>
      'That photo couldn\'t be opened. If it\'s stored in the cloud, check your connection or pick another.';

  @override
  String get photoInCloud =>
      'That photo is in iCloud and couldn\'t be downloaded. Check your connection or pick another.';

  @override
  String get pairYours => 'Your color';

  @override
  String get pairPastel => 'Its pastel';

  @override
  String get pastelLess => 'Less pastel';

  @override
  String get pastelMore => 'More pastel';

  @override
  String pastelLevelLabel(int index) {
    return 'Pastel level of color $index';
  }

  @override
  String useColors(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Use these $n colors',
      one: 'Use this color',
    );
    return '$_temp0';
  }

  @override
  String get wheelTitle => 'Color wheel';

  @override
  String get wheelLabel => 'Color wheel. Drag to choose hue and intensity.';

  @override
  String get wheelLightness => 'Lightness';

  @override
  String get wheelUse => 'Use this color';

  @override
  String get photoTitle => 'Pick your colors';

  @override
  String get photoHint => 'Tap or drag over your photo, then add the color.';

  @override
  String get photoHintSwatches =>
      'Tap the photo and add the color, or choose a swatch.';

  @override
  String get photoPaletteTitle => 'Your palette';

  @override
  String photoPaletteRemove(int index, String name, String hex) {
    return 'Remove color $index: $name, $hex';
  }

  @override
  String get photoAdd => 'Add';

  @override
  String get photoAddLabel => 'Add this color to your palette';

  @override
  String get photoAdded => 'Added';

  @override
  String get photoPaletteFull =>
      'Your palette is full. Tap one of its colors to remove it.';

  @override
  String get photoDiscardTitle => 'Discard these colors?';

  @override
  String get photoDiscardBody =>
      'You picked colors from this photo and haven\'t used them yet.';

  @override
  String get photoDiscardKeep => 'Keep picking';

  @override
  String get photoDiscardConfirm => 'Discard';

  @override
  String get photoSwatchesTitle => 'Colors in your photo';

  @override
  String photoSwatchLabel(int index, int count, String name, String hex) {
    return 'Swatch $index of $count: $name, $hex';
  }

  @override
  String photoPickedLabel(String name, String hex) {
    return 'Chosen color: $name, $hex';
  }

  @override
  String get colorNameWhite => 'white';

  @override
  String get colorNameBlack => 'black';

  @override
  String get colorNameGray => 'gray';

  @override
  String get colorNamePink => 'pink';

  @override
  String get colorNameRed => 'red';

  @override
  String get colorNameOrange => 'orange';

  @override
  String get colorNameBrown => 'brown';

  @override
  String get colorNameYellow => 'yellow';

  @override
  String get colorNameGreen => 'green';

  @override
  String get colorNameTurquoise => 'turquoise';

  @override
  String get colorNameBlue => 'blue';

  @override
  String get colorNameViolet => 'violet';

  @override
  String get colorNameMagenta => 'magenta';

  @override
  String colorNameLight(String name) {
    return 'light $name';
  }

  @override
  String colorNameDark(String name) {
    return 'dark $name';
  }

  @override
  String get photoImageLabel => 'Your photo. Tap to pick a color.';

  @override
  String get photoUsePalette => 'Use this palette';

  @override
  String get cancel => 'Cancel';

  @override
  String get suggestionsTitle => 'Suggestions';

  @override
  String get suggestionsOpen => 'Palette ideas';

  @override
  String get suggestionsFrom => 'From your color';

  @override
  String get suggestionsChange => 'Change';

  @override
  String get suggestionsOrder => 'From more to less pastel';

  @override
  String suggestionsPreviewTag(String name) {
    return 'Preview · $name';
  }

  @override
  String get harmonyMono => 'One hue';

  @override
  String get harmonyMonoDesc => 'Your color, from more to less light';

  @override
  String get harmonyNeighbors => 'Neighbors';

  @override
  String get harmonyNeighborsDesc => 'Your color with the hues next to it';

  @override
  String get harmonySoftOpposite => 'Soft opposite';

  @override
  String get harmonySoftOppositeDesc => 'Your color and a muted opposite';

  @override
  String get harmonyTrio => 'Trio';

  @override
  String get harmonyTrioDesc => 'Three hues, evenly spaced';

  @override
  String get harmonyQuartet => 'Quartet';

  @override
  String get harmonyQuartetDesc => 'Four hues, the liveliest';

  @override
  String useSuggestion(String name) {
    return 'Use the $name palette';
  }

  @override
  String get useShort => 'Use';

  @override
  String swatchesLabel(String list) {
    return 'Swatches: $list';
  }

  @override
  String openWallpaper(String style, int seed) {
    return 'Open wallpaper $style, seed $seed';
  }

  @override
  String get settingsBackupSection => 'Favorites and recipes';

  @override
  String get backupExport => 'Export favorites';

  @override
  String get backupExportDesc => 'Save a copy in a file';

  @override
  String get backupExportEmpty =>
      'Nothing to export yet: heart a wallpaper first';

  @override
  String get backupImport => 'Import favorites';

  @override
  String get backupImportDesc => 'Bring back favorites from a backup file';

  @override
  String get backupSaved => 'Backup saved.';

  @override
  String get backupSaveFailed => 'The backup couldn\'t be saved. Try again.';

  @override
  String get backupReadFailed => 'The file couldn\'t be read. Try again.';

  @override
  String get backupPickerUnavailable =>
      'The file picker isn\'t available right now. Try again in a moment.';

  @override
  String get backupInvalid =>
      'That file isn\'t a Pastelia favorites backup, so nothing was changed.';

  @override
  String get backupTooLarge =>
      'That file is too big to be a favorites backup, so nothing was changed.';

  @override
  String get backupExportTooLarge =>
      'Your favorites backup exceeds the 2 MiB limit and couldn\'t be saved.';

  @override
  String get backupImportEmpty => 'That backup has no favorites.';

  @override
  String backupImportAdded(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n favorites restored.',
      one: '1 favorite restored.',
    );
    return '$_temp0';
  }

  @override
  String backupImportDuplicates(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n duplicates skipped.',
      one: '1 duplicate skipped.',
    );
    return '$_temp0';
  }

  @override
  String backupImportNewer(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other:
          '$n come from a newer version of Pastelia: they\'re kept and will show up after you update.',
      one: '1 comes from a newer version of Pastelia: it\'s kept and will show up after you update.',
    );
    return '$_temp0';
  }

  @override
  String get rateApp => 'Rate Pastelia';

  @override
  String get rateAppDesc => 'Opens its page in the store';

  @override
  String get openRecipe => 'Open a recipe';

  @override
  String get openRecipeDesc => 'Paste the code of a wallpaper';

  @override
  String get openRecipeBody =>
      'Paste the code you copied from Pastelia. It brings back the style, version, colors and adjustments.';

  @override
  String get recipeCodeField => 'Recipe code';

  @override
  String get recipeEmpty => 'Paste a code first.';

  @override
  String get recipeInvalid =>
      'That isn\'t a valid recipe. Copy the whole code again.';

  @override
  String get recipeNewer =>
      'This recipe comes from a newer version of Pastelia. Update the app to open it.';

  @override
  String get copyRecipe => 'Copy recipe';

  @override
  String get recipeCopied =>
      'Recipe copied. Paste it wherever you want to keep it; Settings › Open a recipe brings it back.';

  @override
  String get recipeCopyFailed => 'The recipe couldn\'t be copied.';

  @override
  String get backToPrevious => 'Back to the previous one';

  @override
  String get keepColors => 'Keep these colors';

  @override
  String get keepColorsOnHint =>
      'On. Another version changes only the composition.';

  @override
  String get keepColorsOffHint =>
      'Off. Another version also changes the colors.';

  @override
  String get previewToneLight => 'Clock and icons light';

  @override
  String recipeHintVersion(int n) {
    return 'version $n';
  }

  @override
  String get recipeHintOwnColors => 'own colors';

  @override
  String get recipeHintAdjusted => 'adjusted';

  @override
  String favoritePosition(int position, int total) {
    return '$position of $total';
  }

  @override
  String openWallpaperAmong(String style, int seed, String detail) {
    return 'Open wallpaper $style, seed $seed, $detail';
  }

  @override
  String removeFromFavoritesAmong(String style, int seed, String detail) {
    return 'Remove wallpaper $style, seed $seed, $detail, from favorites';
  }

  @override
  String get allStylesAction => 'See all';

  @override
  String get allStylesActionLabel => 'See all styles with these colors';

  @override
  String get allStylesTitle => 'All styles';

  @override
  String get allStylesColors => 'With these colors';

  @override
  String get allStylesNote =>
      'Tap one to go back to the wallpaper in that style. The colors and the seed stay the same.';

  @override
  String get backToOriginal => 'Back to the original';

  @override
  String get backToOriginalHint =>
      'Brings back the wallpaper as it was when you opened it, with its style, colors and adjustments.';

  @override
  String get galleryColorsHint => 'Change this wallpaper\'s colors';

  @override
  String get galleryToStart => 'Back to the start';
}
