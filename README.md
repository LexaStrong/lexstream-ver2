# LexStream

A modern Flutter application for streaming, tracking, and managing anime across Android, iOS, and Web (including mobile web & Vercel hosting), with AniList, MyAnimeList, and Simkl sync.

<p align="center">
  <img src="lib/assets/icons/logo.png" width="220" height="220" alt="LexStream logo">
</p>

<p align="center">
  <a href="https://github.com/LexaStrong/LexStream/releases"><img src="https://img.shields.io/github/downloads/LexaStrong/LexStream/total.svg?style=for-the-badge&color=4DA3FF" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/Made_With-Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white" alt="Made with Flutter">
  <img src="https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20Web-4DA3FF?style=for-the-badge" alt="Platforms">
</p>

## Highlights

- **Cobalt Blue Theme**: Default deep midnight & cobalt blue theme (`CobaltBlue`) with light/dark variants and customizable themes.
- **Anikoto Default Server**: Uses **Anikoto** as the default built-in streaming provider, followed by AnimeOnsen, AniZone, Animegg, and ReAnime in the server selector.
- **Responsive Web & Mobile Web**: Adaptive layouts (`PlatformInfo.isMobileLayout`) for phones, tablets, and desktop browsers, ready for **Vercel** deployment via `vercel.json`.
- **Tracker Sync**: AniList, MyAnimeList, and Simkl integration.

## Installation

### Android

Download the latest APK from the [GitHub Releases](https://github.com/LexaStrong/LexStream/releases/latest) page and install it on your device.

### Web (Vercel)

1. Build the Flutter web bundle:
   ```sh
   flutter build web --release --dart-define-from-file=.env
   ```
2. Deploy `build/web` to Vercel (configured via [`vercel.json`](vercel.json)):
   ```sh
   vercel --prod
   ```

> **Note:** Desktop production targets (Linux, macOS, Windows) are currently disabled and commented out in the build workflows and packaging scripts for future updates.

## Building from Source

1. Clone the repository:
   ```sh
   git clone https://github.com/LexaStrong/LexStream.git
   cd LexStream
   ```
2. Install dependencies:
   ```sh
   flutter pub get
   ```
3. Configure `.env` (see `.env_example` for `SIMKL_CLIENT_ID`, `SIMKL_CLIENT_SECRET`, `COMMENTUM_API_URL`, and `DISCORD_APP_ID`).
4. For Android release builds, place your signing keystore in `android/app/` and configure `android/key.properties`.
5. Build:
   ```sh
   ./astrm build apk --release
   ./astrm build web --release
   ```

## License

This project is licensed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE) for details.

## Disclaimer

- LexStream does not host or distribute any media files. All content is fetched from third-party websites and APIs.
- The developer(s) of LexStream are not responsible for the nature, legality, or misuse of any third-party content. Users are advised to comply with applicable local laws and regulations.

## Maintainer

- [LexaStrong](https://github.com/LexaStrong)
# lexstream-ver2
