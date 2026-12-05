# Shorts Studio v3 (YouTube Shorts, FB Reels & TikTok)

## 1. Flutter Dependencies (`pubspec.yaml`)
```yaml
dependencies:
  dio: ^5.7.0
  shared_preferences: ^2.3.2
  path_provider: ^2.1.4
  gal: ^2.3.0
  youtube_explode_dart: ^2.2.3
  ffmpeg_kit_flutter_min_gpl: ^6.0.3
  video_player: ^2.9.2
```

## 2. Android Permissions (`AndroidManifest.xml`)
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
```

## 3. Colab AI Backend (`colab_backend/`)
1. Open Google Colab and switch Runtime to **T4 GPU**.
2. Upload `colab_backend/server.py` and `colab_backend/colab_runner.py`.
3. Run `!python colab_runner.py` and copy the printed `https://xxxx.trycloudflare.com` URL into the Flutter app's **Setup GPU** sheet.

## 4. Integrating with Claude / Claude Code
Unzip into your workspace and tell Claude:
> "Read `CLAUDE_PROMPT.md` and integrate `ShortsStudioScreen` and its services into my Flutter app matching the exact UI design."
