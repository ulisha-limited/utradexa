# U-TRADE brand icon

Master files (not bundled in the app):

| File | Use |
| --- | --- |
| `utrade_icon_1024.png` | Master icon, 1024 px, white background |
| `utrade_icon_tight_1024.png` | Same, cropped tight to the artwork |
| `play_store_icon_512.png` | Google Play listing icon (512 px, no alpha) |

Generated sizes in the project:

- **App logo** — `assets/images/logo.png` (128 px) plus `2.0x/`, `3.0x/`, `4.0x/`
  variants; drawn by `GlobeMark` / `BrandLogo` in `lib/core/widgets/brand_logo.dart`.
- **Android** — `mipmap-*/ic_launcher.png` (48–192 px), `ic_launcher_round.png`,
  adaptive `ic_launcher_foreground.png` (108–432 px, artwork inside the 66 dp safe
  zone) with a white background, `ic_launcher_monochrome.png` for Android 13+
  themed icons, and `drawable-*/launch_logo.png` for the pre-Android-12 splash.
- **iOS** — every size in `AppIcon.appiconset` (20–1024 px, no alpha) and the
  launch image.
- **Web** — `favicon.png`, `icons/favicon-16/32/48.png`, `icons/apple-touch-icon.png`
  (180 px), `icons/Icon-192/512.png` and maskable versions with an 80 % safe zone.

The artwork sits on white, so it is always shown on a white tile (launchers,
in-app badge on dark backgrounds) rather than cut out.
