**English** · [Español](CHANGELOG.es.md)

# Changelog

## 1.4.1 · 2026-12-22

### Fixed

- In the detail view, the button that applies the wallpaper (or saves it to Photos) is always in sight below the options. On narrower phones only its edge showed until you scrolled the card. To make room, "Back to the previous one" is now an icon next to "Keep these colors".
- With one style hidden, the gallery keeps the filter and "Surprise me" side by side ("All but 1") instead of stacking them and covering more of the wallpaper.
- The hint in "Styles I don't want to see" now says that your favorites keep rotating, even in a hidden style. On iPhone it no longer mentions the rotation, which is only on Android.
- "Back to the previous one" is announced to screen readers as a dimmed button while there is nothing to go back to.
- Generating the Android rotation's backgrounds leaves more room for the interface to respond.

## 1.4.0 · 2026-12-18

### Added

- Three new styles: Pebbles (smooth ceramic stones with soft volume), Prism (fluted glass over soft color) and Terrazzo (polished stone with mineral chips). Fifteen styles in all, each with its own featured wallpapers.
- "See all" next to the style strip in the detail view: a grid with every style drawn with your colors and seed. Tap one to go back to the wallpaper in that style; close it without choosing and nothing changes.
- "Back to the original" in the Adjust tab: it brings back the wallpaper exactly as it was when you opened it (style, version, colors and adjustments), however much you changed since.
- In the gallery, the color squares are now a shortcut to "Your colors" for the wallpaper on show. Closing it without confirming leaves the gallery where it was.
- The gallery remembers where you left each filter. Going back to a style or a color finds its place instead of the first wallpaper, and "Back to the start" in the filter panel takes you to the featured ones.
- "Styles I don't want to see" in the gallery filter, under "All styles": uncheck the styles you would rather not see (for example "all but Terrazzo"). They stay out of the mixed gallery, "Surprise me" and the Android Surprise rotation; one style always stays on. "See all" in the detail view still shows every style. The gallery says "All but 2" in its filter and keeps a place for it, apart from "All".

### Fixed

- The magnifier in the photo color picker shows the real colors of the photo, no longer darkened by its shadow.
- The colored squares at the top of the detail view match the colors you chose in "Your colors" (three colors, three squares), not a fourth one derived from them.
- Text buttons ("Get started", "Open", "Surprise me", "Back to the previous one"...) now announce their name as one button to screen readers.
- Two quick taps on "Another version" now always make two versions, even if the first one is still being drawn.
- In the gallery card, with very large text the style name (for example "Composition") no longer breaks mid-word: "Open" moves below the name when they do not fit side by side.

## 1.3.0 · 2026-12-14

- Rotation shows the last backgrounds your phone displayed (up to six, newest first). Tap one to open it and save it to your favorites, tweak it or set it. Hearts mark the ones you already saved.
- The generate button in Rotation now fits your source: new backgrounds with Surprise, a refresh of the extra versions with one or two favorites, and with three or more an explanation and a shortcut to your favorites, because the same ones would come back.
- "Keep these colors" next to "Another version" in the detail view: with it on, another version changes only the composition and keeps the colors, also for gallery wallpapers.
- From a photo you can now pick up to 4 colors in one go, from the photo's main colors or anywhere you tap, and use them as your palette.
- Android's wallpaper rotation keeps a wallpaper visible when you save your first favorite or remove your last one.
- Rotation says when the animated wallpaper is only on the Home screen or only on the Lock screen (Android 14 and later).
- The favorites backup file is named in the app's language (for example, pastelia-favorites-2026-12-14.json).
- After you set the animated wallpaper, the Pastelia icon opens the app again, not the system wallpaper preview (seen on OxygenOS).
- The RGB hint under the color code shows the current color, and Spanish settings write «favoritos» in lowercase.
- Two quick taps on "Another version" no longer untick "Keep these colors": "Back to the previous one" now keeps its place, dimmed until there is something to go back to.
- Leaving the photo color picker with colors you have not used yet asks before discarding them.

## 1.2.2 · 2026-12-11

- When you raise the number of backgrounds in Rotation, the progress bar counts the total (for example, 15 of 20), and the backgrounds already made are kept even if you change the number while they are being generated.
- On iPhone, the gallery's filter buttons and "Surprise me" no longer split words when a filter has a long name (on Android this arrived in 1.1.0).

## 1.2.1 · 2026-12-11

- Rotation: choose how many backgrounds are generated (from 5 to 50) and make a fresh batch whenever you get tired of the current ones.
- A progress bar shows how many backgrounds are done and how many are left while they are being generated.
- Rotation is also in Settings, and when you save your first favorite the app lets you know you can rotate them.

## 1.2.0 · 2026-12-10

- On Android, turn on an animated wallpaper from Favorites that changes when you unlock your phone or every day, using your favorites or Surprise.

## 1.1.1 · 2026-12-10

- The donation link in Settings (Android) now opens Buy Me a Coffee.

## 1.1.0 · 2026-12-09

- Save a copy of your Favorites to a file and restore it on another device, including between Android and iPhone (Settings › Favorites and recipes). When you import, the app tells you how many were added and how many were already there.
- Copy a wallpaper's recipe (style, version, palette and adjustments) and open it on another device or keep it in a note. The app never reads the clipboard on its own.
- "Back to the previous one" undoes the last "Another version", along with its palette and "Your colors".
- The preview in the detail screen shows the clock and icons in light or dark so you can check they are readable.
- "Your colors": the eyedropper has a magnifier, and its swatches from the photo can be navigated with TalkBack and VoiceOver. It also warns you if the photo is only in iCloud.
- New featured wallpapers for Composition.
- "Rate Pastelia" in Settings, and from time to time the store asks for a rating (never on the welcome screen or right after an import).
- A lighter gallery and thumbnails, and the saved image has a shorter name.
- Accessibility: similar favorites can be told apart with a screen reader, and the style strip works with a keyboard.

- Asks for a review on Google Play and the App Store, with the system dialog and only after you have used the app for a few days.

## 1.0.0 · 2026-12-08

- First version for iPhone (iOS 16 or later), on the App Store.
- "Use" no longer breaks across lines in the palette ideas, and "Surprise me" and the style strip names are fully readable with large text.
- On phones the app stays in portrait; on tablets the detail screen shows the card to one side in landscape.
- "Save image" saves `pastelia-<code>.png` to the Pastelia album (Android).
- A slow drag in the gallery also moves to another wallpaper, and the remove buttons in Favorites name their wallpaper.
- The detail screen comes back after a change of system theme or font.
- "Another version" changes at least one pigment of the wallpaper, keeps the light Composition wallpapers, and checks the neighboring colors when compared with Mesh.
- In Favorites, "Undo" only restores the last deletion if the list is still as it was after the wallpaper was removed.

## 0.2.0 · 2026-12-05

- Explore 12 abstract styles in a new interface. The full-screen gallery mixes styles from the first pass and interleaves the featured wallpapers.
- Create a palette with "Your colors". Enter one to four colors by HEX or RGB, pick them on the wheel or take them from a photo with the eyedropper. Adjust the pastel version of each color and browse suggested palettes.
- The swatches in the gallery and the detail screen reflect the wallpaper's pigments. The strip in the detail screen keeps the palette and the seed when you compare styles.
- "Another version" combines a new composition with harmonious colors and keeps your custom palettes.
- "Your colors" remembers your source colors and their pastel level while you are in the detail screen. Confirming without changes keeps the wallpaper.
- The gallery remembers the wallpaper and the filters you were exploring. "Surprise me" respects the style and color family you chose.
- Compatible favorites stay available even if the file also contains recipes from a newer version.
- The welcome screen introduces the 12 styles and "Your colors".

## 0.1.0 · 2026-12-04 (internal test)

- New icon: a phone with a pastel mesh on a lilac background.
- Settings: link to the privacy policy.
- First development version: the "Mesh" style (pastel gradient meshes generated on the phone), exported as a PNG at the screen's resolution.
- "Peach" interface: an endless gallery with style and color filters, a detail screen with adjustments (softness, grain and amount), "Another version", applying to the home screen, lock screen or both (Android) or saving to Photos with instructions (iOS), favorites with reordering, settings (light, dark or system theme; Spanish and English; Ko-fi) and a welcome screen.
