# Privacy policy

*Last updated: 2026-12-18 · Applies to Pastelia for Android and iOS (all versions).*

Courtesy translation. The Spanish version of this policy is the one that applies.

Pastelia is an endless gallery of abstract pastel wallpapers that are drawn on your device from a seed. It is free of charge and works entirely on your device. Its source code is published under the GPL-3.0 license at [github.com/dferrandizmont/pastelia](https://github.com/dferrandizmont/pastelia).

The data controller for everything described here is Daniel Mont Ferrandiz (DanielMF), Spain. Contact: pastelia@mainshai.com.

## What the app does with your data

| Data | What for | Where it goes |
| --- | --- | --- |
| Favorites | Remembering the wallpapers you mark with the heart and the order you want them in | Each favorite is stored as a "recipe" (a short code that describes how to draw the wallpaper, not an image) together with the date you added it. If you made the wallpaper with your own colors, the recipe includes those colors. They are kept in a file in the app's private storage on your device (no other app can read it). If the file gets damaged, the app starts a new list and keeps the original in that same private storage. They are never sent anywhere. |
| Settings | Remembering how you want the app: theme, language, whether you have seen the welcome screens and the preferences of two features that are not active yet (changing the wallpaper automatically and the system colors); on Android, also the last wallpaper you applied (its recipe) and whether it went on the home screen, the lock screen or both | They are kept in another file in the app's private storage. They are never sent anywhere. |
| Thumbnails | Keeping the gallery smooth without drawing every wallpaper again | They are stored as images in the app's cache, up to 64 MiB; the app deletes the oldest ones and the system can clear the cache at any time. They only contain wallpapers drawn by the app. They are never sent anywhere and never go into the app's backups. |
| Image you save | Keeping the wallpaper as a picture on your device | When you tap "Save image" (or "Save to Photos" on iOS), the app draws the wallpaper at your screen's resolution and adds it to your gallery: on Android, to the *Pictures* folder; on iOS, to Photos. From then on it is just another picture on your device: your gallery can see it, and so can any app you have given access to your photos; if you use a photo backup service, it copies it according to your settings and its own terms. The image only contains the drawn wallpaper, with no watermark and none of your data. |
| Wallpaper (Android) | Setting the wallpaper on the home screen, the lock screen or both | The app draws the wallpaper into a temporary file and hands it to Android, which stores and manages it like any other wallpaper, and then deletes the temporary file. |
| Photo you pick a color from | Taking colors from one of your photos in "Your colors" | Only if you use the eyedropper. You choose the photo in the system photo picker, which gives the app only that photo. The app receives a temporary copy in its private temporary storage (no other app can read it), reads it on your device at a reduced size so you can tap a color, and deletes the copy as soon as it has read it; while you pick the color, the photo is only in the app's memory. The app does not analyze what is in the photo or use its date or location. All the app keeps from the photo is the color you choose, which becomes part of the wallpaper's recipe. If the app is closed just as it is receiving the photo, the copy may stay in that private temporary storage: on Android, the app looks for it and deletes it the next time it opens; if it cannot find it, and on iOS, the system deletes it when it cleans up temporary files, or you do by clearing the app's cache or data or uninstalling it. It is never sent anywhere. |

On iOS an app cannot set the wallpaper, so Pastelia saves it to Photos and explains how to set it from the iOS Settings app.

To delete favorites, remove them on the *Favorites* screen. You can also clear the app's data in Android's settings; uninstalling the app deletes everything it keeps in its private storage and its cache. On iOS, device backups you have already made with iCloud or with your computer keep the favorites and settings files until you delete those backups (see *Backups and moving to a new device*). The images you saved to your gallery or to Photos are yours and stay there until you delete them.

## Permissions

- **Android:** the only permission it asks for is setting the wallpaper (`SET_WALLPAPER`). It is a normal permission that Android grants on install, without asking you. Saving images to your gallery needs no permission. To pick a photo in "Your colors" it uses the Android photo picker, which needs no permission either: it only lets you choose, and gives the app the photo you choose. If the photo you choose is stored in the cloud, it is the system picker that downloads it, not the app.
- **iOS:** the first time you save a wallpaper, iOS asks you to let Pastelia *add* photos to your library. It is an add-only permission: the app cannot see, read or delete your photos. You can withdraw it at any time in the iOS Settings app; the app will then be unable to save wallpapers to Photos. To pick a photo in "Your colors" it uses the iOS photo picker, which asks for no permission and gives the app only the photo you choose; the app cannot see the rest of your library. If the photo you choose is stored in the cloud, it is the system picker that downloads it, not the app.

## What the app does not do

- It has no accounts, no ads, no purchases, no analytics, no trackers, no crash reporting and no third-party libraries that collect data.
- On Android it does not declare the `INTERNET` permission, so the app has no network access. On iOS it has no code that connects to the internet: everything is drawn on your device.
- Apart from the photo you choose to pick a color from, it does not read your photos, your contacts, your location or any other data on your device.
- It does not share data with anyone.

## Backups and moving to a new device

- **Android:** the app asks Android to exclude all its data from cloud backups. It only lets the favorites and settings files move to a new device in a direct device-to-device transfer (by cable or phone to phone, when you set up a new one). Android does that transfer, without going through the app or through us. The thumbnail cache and the temporary copy of a photo are never copied.
- **iOS:** like any app's files, the favorites and settings files are included in the device backups you make with iCloud or with your computer, if you have them turned on. Apple manages them under its own terms; we have no access to them. The thumbnail cache and the temporary copy of a photo are not included.

## Links

*Settings › About* has a link to this privacy policy, another to support the project with a donation (Android only) and, in versions of the app that include it, another to its source code repository on GitHub. The donation link opens our page on an external donation service: Buy Me a Coffee (https://buymeacoffee.com/danielmf.dev) or, in versions of the app from before the change of service, Ko-fi. Tapping them opens the link in another app on your device, normally your browser, and from then on that website's own terms apply. The app sends nothing when it opens them. *Licenses* shows the licenses of the software the app uses, inside the app and without connecting to anything.

## Donations

Donating is voluntary and does not unlock anything in the app. If you donate, you do it on the donation service's website, and both that service and whoever processes the payment process your data under their own privacy policies:

- **Buy Me a Coffee** (Publisherr, Inc., United States) is the service we use now. The payment is processed by Stripe. For each donation we receive the name you give, your email address, your message if you write one, the amount and the date. According to its policy, Buy Me a Coffee shows donors' names and messages on our public page by default (you can change this in your Buy Me a Coffee settings), and it processes the data in the United States and in other countries where its providers operate, relying on standard contractual clauses for transfers from the EU.
- **Ko-fi** is the previous service: versions of the app from before the change of service link to it. The payment is processed by PayPal or Stripe. For each donation we receive the name you give, the amount, the date, your message if you write one and, depending on the payment method, your name and your email address.

We use these details only to handle the donation and thank you for it. We keep them until four years after the filing deadline for the tax year of the donation, the period during which the Spanish tax authority can review it. The legal bases are the relationship you start by donating (GDPR Art. 6(1)(b)) and compliance with our tax obligations (Art. 6(1)(c)). We do not combine them with anything from the app, which holds no data about you.

## The website

The website [pastelia.mainshai.com](https://pastelia.mainshai.com/), where this policy is published, uses no analytics and no cookies. It is served by Cloudflare.

## If you email us

The app sends nothing. If you write to [pastelia@mainshai.com](mailto:pastelia@mainshai.com), we use your email address, your name if you give it and what you tell us (including anything you attach) to answer you and deal with your question. If you exercise a data protection right, we process your request to meet our obligations under the GDPR (Art. 6(1)(c)). If we need to keep a conversation for a legal claim, we do so for as long as necessary for our legitimate interest in establishing, exercising or defending that claim (Art. 6(1)(f)). These providers take part along the way:

- **Cloudflare** (Cloudflare, Inc., United States) receives your message at our domain and forwards it straight away to our mailbox. It does not keep the messages once they are delivered, but it does keep a technical log of each forwarded message (sender, recipient, subject, date, authentication checks and delivery result). We can look at that log for 30 days; Cloudflare does not publish how long it keeps it or whether it can be deleted sooner. If you ask us to delete your data, we will also pass the request on to Cloudflare and tell you the result. Cloudflare also processes the email in the United States.
- **Google** (Gmail; Google Ireland Limited) is the mailbox where we read your message, store our replies and keep the conversation. A Gmail filter sends a copy of the messages we receive to Proton. Google may also process this data in the United States.
- **Proton** (Proton AG, Switzerland) keeps that copy of the messages we receive, as a backup. We do not reply from it.
- **Resend** (Plus Five Five, Inc., United States) sends our replies: we write them in the mail program on our computer and they go out through its sending server. According to its documentation, it keeps the content of each reply and its delivery log in the United States for 30 days and then deletes them; they cannot be deleted sooner except by asking Resend. If you ask us to delete your data, we will ask Resend too and tell you the result.

We do not add invisible images to our replies, or links that record whether you open them or tap them: Resend's open and click tracking is turned off.

For ordinary inquiries, we rely on our legitimate interest in replying. We do not add your address to a mailing list. We keep the conversation in Gmail (and in the mail program on our computer, which syncs with Gmail) and the copy in Proton for at most one year from the last message of the conversation, unless we need to keep them longer to deal with a complaint or claim. We run a clean-up every three months, and each time we delete whatever would reach one year before the next one. If we stop using any of those services, we delete whatever is in it. If you ask us to delete your messages sooner and the right to erasure applies, we delete them from all of them. If we need to keep any data, we will explain what we keep and why.

Cloudflare, Google and Resend may process data in the United States. Cloudflare, Inc. and Google LLC take part in the EU-US Data Privacy Framework (adequacy decision of the European Commission of 10 July 2023); Cloudflare's data processing agreement also includes standard contractual clauses. Resend's data processing agreement includes the European Commission's standard contractual clauses, and Resend states that it also takes part in the EU-US Data Privacy Framework. Proton is in Switzerland, which has an adequacy decision from the European Commission.

You can email pastelia@mainshai.com to access or correct your data, request erasure or restriction of processing, or object to processing based on our legitimate interests. If you donated, you can also ask for the portability of your donation data. In addition, you can complain to the Spanish data protection authority (Agencia Española de Protección de Datos).

The project's GitHub repository is public: if you open an issue there, what you write will be public and GitHub's privacy policy will apply.

## Children

The app does not collect personal data from anyone, including children. If you are under 14 and want to write to us, ask your mother, father or guardian to do it for you. To donate you must be an adult: Buy Me a Coffee only accepts people aged 18 or over. If you are under 18, do not donate; if you want to support the project, tell your mother, father or guardian so that, if they wish, they can donate in their own name.

## Changes and contact

This policy is published at [pastelia.mainshai.com/privacy](https://pastelia.mainshai.com/privacy/). Changes will appear there and in the release notes. If you have questions, email [pastelia@mainshai.com](mailto:pastelia@mainshai.com).
