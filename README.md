**English** · [Español](README.es.md)

<p align="center">
  <img src="docs/readme/en/header.png" alt="Pastelia: pastel wallpapers that never run out" width="1024">
</p>

# Pastelia

[![Code: GPL-3.0](https://img.shields.io/badge/Code-GPL--3.0-C8714C)](LICENSE)
[![Version](https://img.shields.io/github/v/release/dferrandizmont/pastelia?include_prereleases&label=version&color=C8714C)](https://github.com/dferrandizmont/pastelia/releases)
[![Downloads](https://img.shields.io/github/downloads/dferrandizmont/pastelia/total?label=downloads&color=C8714C)](https://github.com/dferrandizmont/pastelia/releases)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy_me_a_coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/danielmf.dev)

Pastelia draws abstract pastel wallpapers on your device from a reproducible seed, across 12 styles from soft meshes to paper cutouts, silk and organic shapes. Swipe through an endless full-screen gallery, adjust any wallpaper or build a palette from your own colors, with no photos required, no AI and no downloads.

**Free · No ads · No account · Works offline · Open source**

## Download

<p>
  <a href="https://play.google.com/store/apps/details?id=es.pastelia.app"><img src="https://img.shields.io/badge/Google_Play-Download-414141?logo=googleplay&amp;style=for-the-badge" alt="Download on Google Play"></a>
  <!-- Enable when the public repository opens (1.1.0) with a public APK in /releases/latest (also check the version and downloads badges above):
  <a href="https://github.com/dferrandizmont/pastelia/releases/latest"><img src="https://img.shields.io/badge/Available_on-GitHub-181717?logo=github&amp;style=for-the-badge" alt="Available on GitHub"></a>
  -->
  <a href="https://apps.apple.com/app/id6844732031"><img src="https://img.shields.io/badge/App_Store-Download-0D96F6?logo=appstore&amp;style=for-the-badge" alt="Available on the App Store"></a>
</p>

Available for Android 10 or later on Google Play and for iPhone with iOS 16 or later on the App Store. Website: [pastelia.mainshai.com](https://pastelia.mainshai.com).

<!-- Enable when the public repository opens (1.1.0) with a public APK in /releases/latest:
<details>
<summary>Install the APK from GitHub</summary>

1. Download the `.apk` file from the [latest release](https://github.com/dferrandizmont/pastelia/releases/latest) on your Android device.
2. Open the downloaded file.
3. If Android asks, allow your browser or file manager to install apps from unknown sources, then confirm.

</details>
-->

## Screenshots

<p>
  <a href="docs/readme/en/01-gallery.png"><img src="docs/readme/en/01-gallery.png" width="19%" alt="Full-screen gallery showing a pink Cutout wallpaper, thumbnail strip and Surprise me button"></a>
  <a href="docs/readme/en/02-styles.png"><img src="docs/readme/en/02-styles.png" width="19%" alt="Wallpaper detail with clock and icons preview, style strip and apply buttons"></a>
  <a href="docs/readme/en/03-colors.png"><img src="docs/readme/en/03-colors.png" width="19%" alt="Your colors screen with HEX and RGB input, photo eyedropper, palette ideas and pastel slider"></a>
  <a href="docs/readme/en/04-ideas.png"><img src="docs/readme/en/04-ideas.png" width="19%" alt="Suggested palettes created from one color, ordered from more to less pastel"></a>
  <a href="docs/readme/en/05-favorites.png"><img src="docs/readme/en/05-favorites.png" width="19%" alt="Favorites grid displaying saved wallpapers"></a>
</p>

<details>
<summary>More screenshots</summary>

<p>
  <a href="docs/readme/en/06-style.png"><img src="docs/readme/en/06-style.png" width="19%" alt="Same seed and palette switched to the Frosted style in one tap"></a>
  <a href="docs/readme/en/07-d-dark.png"><img src="docs/readme/en/07-d-dark.png" width="19%" alt="Full-screen gallery in the dark theme"></a>
</p>

</details>

Tap a screenshot to enlarge it.

## Features

- **Endless gallery.** Every wallpaper is drawn on your device from a seed, mixing all 12 styles and featured wallpapers so you never run out.
- **Twelve styles.** Switch between Mesh, Cutout, Module, Relief, Frosted, Ink, Silk, Layers, Dunes, Composition, Blocks and Organic in one tap while keeping the same palette and seed.
- **Your colors.** Pick one to four colors by HEX or RGB, on the color wheel, or from one of your photos with the eyedropper, and adjust how pastel each color is.
- **Palette ideas.** Start from a single color and browse suggested harmonies, from one hue to a four-color quartet, ordered from more to less pastel.
- **Another version and tweaks.** Try another composition with matching colors, or keep your own palette, and adjust softness, grain and amount.
- **Apply or save.** Apply directly to Home, Lock or Both on Android, or save a PNG at your screen's resolution with no watermark (with step-by-step instructions to set it on iPhone).

<details>
<summary>More features</summary>

- **Filters and Surprise me.** Filter the gallery by style and color family (lilac, pink, peach, butter, mint, blue, neutral or earthy), and shuffle within your chosen filter.
- **Clock and icons preview.** Put the card aside to see how a wallpaper looks behind a sample clock and app icons.
- **Lightweight favorites.** Favorites are stored as recipes instead of images, so they take almost no space; you can reorder the list and undo the last removal while the list stays unchanged.
- **Reproduce a wallpaper from its recipe.** A deterministic engine and shader pipeline redraw the same wallpaper from the same recipe (style, seed, palette and tweaks), identically on the same device.
- **Themes and languages.** Choose light, dark or system theme, and switch between English and Spanish inside the app.

</details>

## Privacy

Pastelia runs entirely on your device with no accounts, no ads, no analytics and no internet access; on Android it does not even declare the `INTERNET` permission. Pastelia stores your favorites and settings in the app's private storage; Android allows transferring them when switching devices, and iOS includes them in enabled device backups. When you use the eyedropper, the photo is picked through the system photo picker with no permissions; the app processes it locally and stores only the chosen color in the recipe, though an unexpected close may leave a temporary copy in the cache. Android only requests `SET_WALLPAPER` (granted on install), and iOS asks for add-only Photos access the first time you save an image.

[Privacy policy](https://pastelia.mainshai.com/privacy/) · [Website](https://pastelia.mainshai.com) · Support: **pastelia@mainshai.com**.

## What's new

See [CHANGELOG.md](CHANGELOG.md) or the [releases](https://github.com/dferrandizmont/pastelia/releases).

## Contributing

Bug reports, ideas and translations are welcome. How to build, test and contribute: [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Source code: [GPL-3.0](LICENSE). The wallpapers you generate with Pastelia are yours to use however you like, with no conditions. Typeface: [Bricolage Grotesque](app/assets/fonts/BricolageGrotesque-OFL.txt) (SIL Open Font License 1.1).
