<div align="center">
  <img src="android/app/src/main/res/drawable-nodpi/namamo.png" width="78" alt="Namamo app icon">
  <h1>Namamo · Android Video &amp; Audio Downloader</h1>
  <p><strong>লিংক দাও, নামায়া দিমু!</strong></p>
  <p>Save an entire video, a short clip or just the audio from a link.</p>
  <p>
    <img alt="Android 10 and above" src="https://img.shields.io/badge/Android-10%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white">
    <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Dart-02569B?style=flat-square&amp;logo=flutter&amp;logoColor=white">
    <img alt="ARM64" src="https://img.shields.io/badge/CPU-ARM64-105949?style=flat-square">
    <img alt="Banglish and English" src="https://img.shields.io/badge/UI-Banglish_%2B_English-653E89?style=flat-square">
  </p>
  <p>
    <a href="https://github.com/suvirdatta/Namamo-Android/releases/download/v0.2.0/Namamo-Android-0.2.0-arm64.apk"><img src="https://img.shields.io/badge/Download_APK-v0.2.0-087F61?style=for-the-badge&amp;logo=android&amp;logoColor=white&amp;labelColor=063B30" alt="Download APK for Android v0.2.0"></a>
    <br>
    <sub>Signed APK · 75.26 MB · Android 10+ · ARM64 &nbsp;·&nbsp; <a href="https://github.com/suvirdatta/Namamo-Android/releases/tag/v0.2.0">Release notes &amp; SHA-256</a></sub>
  </p>
  <p><a href="#screenshots">Screenshots</a> &nbsp;·&nbsp; <a href="#quick-start">Quick start</a> &nbsp;·&nbsp; <a href="#build-from-source">Build an APK</a> &nbsp;·&nbsp; <a href="https://github.com/suvirdatta/Namamo">Windows edition</a></p>
</div>

**Namamo** is a Flutter download manager for Android. It uses yt-dlp, FFmpeg and aria2c to save media from supported video pages, direct links and on-demand **HLS (.m3u8)** playlists. Choose the resolution, audio format and time range before starting a download.

## Screenshots

<table>
  <tr>
    <th width="33%">Banglish home</th>
    <th width="33%">Audio &amp; bitrate</th>
    <th width="33%">Light mode</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/home.png" alt="Namamo Android dashboard in Banglish with link input, platform shortcuts and recent downloads" width="100%"></td>
    <td><img src="docs/screenshots/audio.png" alt="Choosing MP3 audio at 192 kbps for a sample video in Namamo" width="100%"></td>
    <td><img src="docs/screenshots/light.png" alt="Android settings with the Rose accent, download folder and parallel downloads" width="100%"></td>
  </tr>
</table>

<details>
<summary><strong>More screenshots · Iris, Rose and video quality selection</strong></summary>

<p align="center">
  <img src="docs/screenshots/iris.png" width="31%" alt="English home screen in the Iris theme">
  <img src="docs/screenshots/rose.png" width="31%" alt="English home screen in the Rose theme">
  <img src="docs/screenshots/quality.png" width="31%" alt="MP4 download with Best available video quality selected">
</p>

</details>

## Quick start

1. **Paste a link.** Choose **All** or a shortcut for Facebook, YouTube, Instagram or TikTok. Tap **Find formats** to check what the source offers.
2. **Choose what to save.** Select **Video** for MP4 or MKV. Select **Audio** for the original audio, MP3 or M4A. For videos with a known duration, turn on **Download a section** and drag the two handles to set the start and end.
3. **Tap Download.** Follow progress in **Downloads**. Open completed files from **Library** or the **Download/Namamo** folder on your phone.

> **বাংলায় শুরু করুন** — লিংক পেস্ট করে **খুঁইজা দেখি** চাপুন। ভিডিও বা অডিওর কোয়ালিটি বেছে **নামাই ফেলি** চাপুন। ডাউনলোড শেষ হলে **Library** ট্যাবে ফাইলটি পাবেন।

## Video, audio and HLS downloads

| What you want to do | How Namamo handles it |
| --- | --- |
| Save an MP4 or MKV video | Choose an available resolution or set a preferred quality limit in Settings. |
| Extract audio from a video | Select the original track or convert it to MP3 or M4A. Output bitrate options range from 128 to 320 kbps. |
| Download an M3U8 playlist | Paste an on-demand HLS link into **All** or use **Quick Download → HLS / m3u8**. |
| Manage a download queue | Run up to three downloads at a time. Pause, resume, retry or cancel individual jobs. |
| Organize saved media | Choose a destination with the Android folder picker. Remove history entries while keeping the saved files. |
| Customize the interface | Choose Banglish or English, seven accent colors, light or dark mode, font size and progress motion. |

## Frequently asked questions

### Which Android phones can run Namamo?

The default build targets **64-bit ARM phones running Android 10 or later**. Install the [signed APK](https://github.com/suvirdatta/Namamo-Android/releases/download/v0.2.0/Namamo-Android-0.2.0-arm64.apk) or follow the build instructions below.

### Can I download a live stream?

Namamo supports completed, on-demand HLS playlists. Live recording is unavailable. Supported formats depend on the website and the particular link. Private, login-only or DRM-protected media may be unavailable. Save only media you own or have permission to download.

### Where do links and files go?

Namamo runs its download engines on your phone. They contact the source website to retrieve media. History and settings are stored locally. You can turn off **Autofill copied links** in Settings.

## Build from source

Use Flutter 3.29.3 with Dart 3.7.2, JDK 17, Android SDK 35 and NDK 27.0.12077973. Set ANDROID_HOME to the SDK directory and FLUTTER_ROOT to the Flutter SDK. The Gradle wrapper pins Gradle 8.10.2.

~~~sh
git clone https://github.com/suvirdatta/Namamo-Android.git
cd Namamo-Android
flutter pub get
dart analyze lib
flutter build apk --debug --target-platform android-arm64
~~~

For a release build, use the command below and sign the resulting unsigned APK with your own Android signing key.

~~~sh
cd android
./gradlew :app:packageRelease -Ptarget-platform=android-arm64 -Ptree-shake-icons=false
~~~

On Windows use **gradlew.bat**. The release output is under **build/app/outputs/apk/release/** at the project root.

## Code and dependencies

- [Flutter interface](lib/main.dart) handles navigation, format selection, themes and preferences.
- [Android bridge](android/app/src/main/java/com/linkdock/namamo/MainActivity.java) connects Flutter to the Android file picker and download service.
- [Download service](android/app/src/main/java/com/linkdock/namamo/Downloads.java) manages the queue and saves media using Android storage APIs.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12) is bundled as an Android raw resource. [youtubedl-android](https://github.com/JunkFood02/youtubedl-android) provides the runtime, QuickJS, FFmpeg and aria2c.
- Hind Siliguri is distributed under the [SIL Open Font License](src/assets/fonts/OFL.txt).

[Windows edition](https://github.com/suvirdatta/Namamo)
