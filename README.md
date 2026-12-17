<p align="center">
  <img src="src/assets/download-hero.webp" width="210" alt="Namamo media downloader">
</p>

<h1 align="center">Namamo for Android</h1>
<p align="center"><strong>লিংক দাও, নামায়া দিমু!</strong><br>
Save video, audio and on-demand HLS streams on your phone.</p>
<p align="center">Android 10+ · ARM64 · Flutter · Banglish &amp; English</p>

## From link to library

Paste a link on **Home** and tap **Find formats**. Pick an available video resolution or audio format. Use the two handles on the timeline to save a section of a video. The **Downloads** tab shows the queue, and **Library** opens completed files.

| Feature | Options |
| --- | --- |
| Sources | Supported video pages, direct media files and on-demand M3U8 playlists |
| Video | MP4 or MKV, with source-dependent resolution choices |
| Audio | Original audio, MP3 or M4A |
| Queue | One to three parallel downloads, pause, resume, retry and cancel |
| Storage | Downloads/Namamo or a folder selected through Android |
| Appearance | Seven accents, light, dark and system themes, font size and progress motion |

Removing a history entry keeps the saved media on the phone. Website support depends on the source and its access requirements. Use media you own or have permission to download.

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
