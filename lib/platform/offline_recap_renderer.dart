import 'dart:async';

import 'package:flutter/services.dart';

import '../core/nara/nara_voice.dart';
import '../core/recap_to_recap.dart';
import '../core/timeline.dart';
import 'audio_channel.dart';
import 'offline_speech.dart';
import 'render_channel.dart';

class OfflineRenderResult {
  const OfflineRenderResult({required this.path, required this.sizeBytes, required this.durationMs, required this.skipped});
  final String path;
  final int sizeBytes;
  final int durationMs;

  /// Scene ids that were left out (too short or past the end of the video).
  final List<int> skipped;
}

/// Offline mode: makes the finished MP4 on the phone with the app's own Android Media3 renderer (native/RenderEngine.kt).
/// The narration is Nara Mini v1 on the phone (once the voice is downloaded), else the phone's own text-to-speech.
/// The original video file is only read.
class OfflineRecapRenderer {
  OfflineRecapRenderer({
    this.speak,
    OfflineSpeech? speech,
    this.start = RenderChannel.start,
    Stream<RenderEvent>? events,
    this.deleteAudio = AudioChannel.deleteFile,
  })  : _events = events,
        speech = speech ?? OfflineSpeech.instance;

  /// Replaceable in tests: when given it makes the clips and the Nara / system routing is skipped.
  final Future<AudioFile> Function(String text, String name, double rate)? speak;

  /// Nara Mini v1 first, system text-to-speech as the fallback.
  final OfflineSpeech speech;
  final Future<void> Function(Map<String, Object?> job) start;
  final Future<void> Function(String path) deleteAudio;
  final Stream<RenderEvent>? _events;

  /// [videoUri] a `content://` or `file://` link. [sourceMs] and [sourceAspect] are the real size of that video.
  Future<OfflineRenderResult> render({
    required String name,
    required String videoUri,
    required int sourceMs,
    required double sourceAspect,
    required List<RecapScene> scenes,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool bgmDucking,
    required bool videoHasSound,
    MusicTrack? bgm,
    double speechRate = 1.0,
    NaraVoice naraVoice = NaraVoice.koBanyar,
    void Function(double progress, String status)? onProgress,
    bool Function()? canceled,
  }) async {
    final voices = <int, ({String path, int durationMs})>{};
    final made = <String>[];
    try {
      var n = 0;
      for (final s in scenes) {
        if (canceled != null && canceled()) throw Exception('ရပ်လိုက်ပါပြီ');
        n++;
        onProgress?.call(0.02 + 0.28 * (n - 1) / scenes.length, 'အသံထုတ်နေတယ် $n/${scenes.length}');
        final text = s.text.trim();
        if (text.isEmpty) continue;
        try {
          final name = 'r2r_scene_${s.id}';
          final say = speak;
          final f = say != null ? await say(text, name, speechRate) : await speech.speak(text, name, voice: naraVoice, rate: speechRate);
          made.add(f.source);
          voices[s.id] = (path: f.source, durationMs: f.durationMs);
        } on PlatformException catch (e) {
          throw Exception('အသံထုတ်လို့ မရပါ (Scene ${s.id}): ${e.message ?? e.code} — ဖုန်း Text-to-speech ကို စစ်ပါ');
        }
      }

      if (speak == null) await speech.release(); // the ONNX voices are not needed while the video renders

      return await renderPlanned(
        name: name,
        videoUri: videoUri,
        sourceMs: sourceMs,
        sourceAspect: sourceAspect,
        scenes: scenes,
        voices: voices,
        vertical: vertical,
        burnSubtitles: burnSubtitles,
        blurLowerThird: blurLowerThird,
        enhanceColor: enhanceColor,
        bgmDucking: bgmDucking,
        videoHasSound: videoHasSound,
        bgm: bgm,
        onProgress: onProgress,
        progressFrom: 0.30,
        progressTo: 1.0,
      );
    } finally {
      for (final p in made) {
        try {
          await deleteAudio(p);
        } catch (_) {}
      }
    }
  }

  /// The render itself, with narration that already exists ([voices], by scene id). Used by [render] and by callers that
  /// make the voices once and render more than one video from them. [progressFrom]..[progressTo] is the part of the
  /// progress bar this render fills. The voice files are NOT deleted here.
  Future<OfflineRenderResult> renderPlanned({
    required String name,
    required String videoUri,
    required int sourceMs,
    required double sourceAspect,
    required List<RecapScene> scenes,
    required Map<int, ({String path, int durationMs})> voices,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool bgmDucking,
    required bool videoHasSound,
    MusicTrack? bgm,
    void Function(double progress, String status)? onProgress,
    double progressFrom = 0.0,
    double progressTo = 1.0,
  }) async {
    final plan = planRecapRender(scenes: scenes, sourceMs: sourceMs, voices: voices, enhanceColor: enhanceColor);
    if (plan.pieces.isEmpty) throw Exception('Render လုပ်စရာ scene မရှိပါ — အချိန်တွေ စစ်ပါ');

    // "Ducking": the music is played quieter the moment a narration exists (a fixed lower level, not a live follow).
    final music = bgm == null ? null : MusicTrack(source: bgm.source, name: bgm.name, durationMs: bgm.durationMs, volume: bgmDucking ? 0.12 : 0.28, loop: true);
    final job = buildRecapRenderJob(
      name: name,
      videoUri: videoUri,
      sourceAspect: sourceAspect,
      plan: plan,
      vertical: vertical,
      burnSubtitles: burnSubtitles,
      blurLowerThird: blurLowerThird,
      music: music,
      originalVolume: videoHasSound ? 0.18 : 0.0,
    );

    final done = Completer<OfflineRenderResult>();
    final sub = (_events ?? RenderChannel.events).listen((e) {
      if (done.isCompleted) return;
      switch (e) {
        case RenderProgress(:final percent):
          onProgress?.call(progressFrom + (progressTo - progressFrom) * (percent.clamp(0, 100) / 100), 'Render လုပ်နေတယ် $percent%');
        case RenderDone(:final path, :final sizeBytes, :final durationMs):
          done.complete(OfflineRenderResult(path: path, sizeBytes: sizeBytes, durationMs: durationMs, skipped: plan.skipped));
        case RenderFailed(:final message):
          done.completeError(Exception(message));
        case RenderCanceled():
          done.completeError(Exception('ရပ်လိုက်ပါပြီ'));
      }
    });
    try {
      onProgress?.call(progressFrom, 'Render စတင်နေတယ်…');
      try {
        await start(job);
      } on PlatformException catch (e) {
        throw Exception(switch (e.code) {
          'low_storage' => 'ဖုန်းမှာ နေရာ မလောက်ပါ — နေရာလွတ်ပြီး ပြန်စမ်းပါ',
          'busy' => 'နောက်ထပ် render တစ်ခု လုပ်နေတယ် — ပြီးမှ ပြန်စမ်းပါ',
          _ => e.message ?? 'Render မစနိုင်ပါ',
        });
      }
      return await done.future;
    } finally {
      await sub.cancel();
    }
  }

  Future<void> cancel() => RenderChannel.cancel();
}
