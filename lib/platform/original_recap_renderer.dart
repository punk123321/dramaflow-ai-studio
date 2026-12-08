import 'dart:async';

import 'package:flutter/services.dart';

import '../core/nara/nara_voice.dart';
import '../core/original_recap.dart';
import '../core/timeline.dart';
import 'audio_channel.dart';
import 'offline_recap_renderer.dart';
import 'offline_speech.dart';
import 'render_channel.dart';

/// A thumbnail made on the phone: the picture file and the words on it.
class OriginalThumbnail {
  const OriginalThumbnail({required this.path, required this.text});
  final String path;
  final String text;
}

class OriginalOfflineResult {
  const OriginalOfflineResult({required this.master, this.shorts, this.thumbnails = const [], this.notes = const []});
  final OfflineRenderResult master;
  final OfflineRenderResult? shorts;
  final List<OriginalThumbnail> thumbnails;

  /// Things the person should know (a short that was left out, a thumbnail that failed).
  final List<String> notes;
}

/// Offline mode of Original-to-Recap: the narration is made once on the phone — Nara Mini v1 (main + sidekick voice), or the phone's own
/// text-to-speech when that voice is not downloaded (the sidekick a little higher) —
/// then the existing Media3 render engine makes the master video, the vertical short and the thumbnails.
/// The scenes are turned into the same render job as every other recap (see [OfflineRecapRenderer.renderPlanned]).
class OriginalRecapRenderer {
  OriginalRecapRenderer({
    OfflineRecapRenderer? inner,
    this.speak,
    OfflineSpeech? speech,
    this.makeThumbnail = _thumb,
    this.deleteAudio = AudioChannel.deleteFile,
  })  : inner = inner ?? OfflineRecapRenderer(),
        speech = speech ?? OfflineSpeech.instance;

  final OfflineRecapRenderer inner;

  /// Replaceable in tests: when given it makes the clips and the Nara / system routing is skipped.
  final Future<AudioFile> Function(String text, String name, double rate, double pitch)? speak;

  /// Nara Mini v1 first (every one of its four voices works offline, so Dual-Voice Banter does too), system text-to-speech as the fallback.
  final OfflineSpeech speech;
  final Future<String> Function(String videoUri, int atMs, String text, String name) makeThumbnail;
  final Future<void> Function(String path) deleteAudio;

  static Future<String> _thumb(String videoUri, int atMs, String text, String name) async =>
      (await RenderChannel.makeThumbnail(videoUri: videoUri, atMs: atMs, text: text, name: name)).path;

  /// How fast a mood is spoken, and how high the sidekick is.
  static double rateOf(String mood) => switch (mood) {
        'funny' => 1.05,
        'tense' => 0.95,
        'emotional' => 0.92,
        _ => 1.0,
      };
  static double pitchOf(String speaker) => speaker == 'sidekick' ? 1.2 : 1.0;

  /// The Nara voice of a scene: the sidekick lines use the second voice only when Dual-Voice Banter is on.
  static NaraVoice voiceOf(String speaker, bool dualVoice, NaraVoice main, NaraVoice sidekick) =>
      dualVoice && speaker == 'sidekick' ? sidekick : main;

  /// [scenes] must be numbered 1..n in order ([renumberOriginal]).
  Future<OriginalOfflineResult> render({
    required String name,
    required String videoUri,
    required int sourceMs,
    required double sourceAspect,
    required List<OriginalScene> scenes,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool moodBgm,
    required bool videoHasSound,
    required bool makeShorts,
    required List<String> thumbnailTexts,
    MusicTrack? bgm,
    NaraVoice mainVoice = NaraVoice.koBanyar,
    NaraVoice sidekickVoice = NaraVoice.shoon,
    bool dualVoice = false,
    void Function(double progress, String status)? onProgress,
    bool Function()? canceled,
  }) async {
    final voices = <int, ({String path, int durationMs})>{};
    final made = <String>[];
    final notes = <String>[];
    final shortScenes = makeShorts ? pickShortScenes(scenes, renumber: false) : const <OriginalScene>[];
    final wantShort = shortScenes.isNotEmpty;
    final masterTo = wantShort ? 0.62 : 0.92;
    try {
      for (var i = 0; i < scenes.length; i++) {
        if (canceled != null && canceled()) throw Exception('ရပ်လိုက်ပါပြီ');
        final s = scenes[i];
        onProgress?.call(0.02 + 0.2 * i / scenes.length, 'အသံထုတ်နေတယ် ${i + 1}/${scenes.length}');
        final text = s.text.trim();
        if (text.isEmpty) continue;
        try {
          final name = 'orig_scene_${s.id}';
          final say = speak;
          final f = say != null
              ? await say(text, name, rateOf(s.mood), pitchOf(s.speaker))
              : await speech.speak(text, name, voice: voiceOf(s.speaker, dualVoice, mainVoice, sidekickVoice), rate: rateOf(s.mood), pitch: pitchOf(s.speaker));
          made.add(f.source);
          voices[s.id] = (path: f.source, durationMs: f.durationMs);
        } on PlatformException catch (e) {
          throw Exception('အသံထုတ်လို့ မရပါ (Scene ${s.id}): ${e.message ?? e.code} — ဖုန်း Text-to-speech ကို စစ်ပါ');
        }
      }

      if (speak == null) await speech.release(); // the ONNX voices are not needed while the video renders

      // The music of the mood: one track the person picked, played quietly under the narration.
      final master = await inner.renderPlanned(
        name: name,
        videoUri: videoUri,
        sourceMs: sourceMs,
        sourceAspect: sourceAspect,
        scenes: toRecapScenes(scenes),
        voices: {for (final e in voices.entries) e.key: e.value},
        vertical: vertical,
        burnSubtitles: burnSubtitles,
        blurLowerThird: blurLowerThird,
        enhanceColor: enhanceColor,
        bgmDucking: moodBgm,
        videoHasSound: videoHasSound,
        bgm: bgm,
        onProgress: onProgress,
        progressFrom: 0.22,
        progressTo: masterTo,
      );

      OfflineRenderResult? shorts;
      if (makeShorts && !wantShort) {
        notes.add('Short ထုတ်ဖို့ "short_clip" အမှတ်အသားပါတဲ့ scene မရှိလို့ ချန်ထားတယ်');
      }
      if (wantShort) {
        if (canceled != null && canceled()) throw Exception('ရပ်လိုက်ပါပြီ');
        final short = <int, ({String path, int durationMs})>{};
        for (var k = 0; k < shortScenes.length; k++) {
          final v = voices[shortScenes[k].id];
          if (v != null) short[k + 1] = v;
        }
        shorts = await inner.renderPlanned(
          name: '${name}_short',
          videoUri: videoUri,
          sourceMs: sourceMs,
          sourceAspect: sourceAspect,
          scenes: toRecapScenes(shortScenes),
          voices: short,
          vertical: true,
          burnSubtitles: burnSubtitles,
          blurLowerThird: blurLowerThird,
          enhanceColor: enhanceColor,
          bgmDucking: moodBgm,
          videoHasSound: videoHasSound,
          bgm: bgm,
          onProgress: onProgress,
          progressFrom: masterTo,
          progressTo: 0.92,
        );
      }

      final thumbs = <OriginalThumbnail>[];
      if (thumbnailTexts.isNotEmpty) {
        onProgress?.call(0.94, 'Thumbnail လုပ်နေတယ်…');
        // Frames from the hook, then the short clips, then the first scenes.
        final frames = <double>[
          for (final s in scenes.where((s) => s.isHook)) s.sourceStart,
          for (final s in shortScenes) s.sourceStart,
          for (final s in scenes) s.sourceStart,
        ].map((sec) => ((sec + 1) * 1000).round().clamp(0, sourceMs > 0 ? sourceMs : 1 << 31).toInt()).toList();
        final used = <int>{};
        var n = 0;
        for (final t in thumbnailTexts.take(3)) {
          final at = frames.firstWhere((f) => !used.contains(f), orElse: () => frames.isEmpty ? 1000 : frames.first);
          used.add(at);
          n++;
          try {
            thumbs.add(OriginalThumbnail(path: await makeThumbnail(videoUri, at, t, '${name}_thumb_$n'), text: t));
          } on PlatformException catch (e) {
            notes.add('Thumbnail $n မရပါ: ${e.message ?? e.code}');
          }
        }
      }
      onProgress?.call(1.0, 'ပြီးပါပြီ');
      return OriginalOfflineResult(master: master, shorts: shorts, thumbnails: thumbs, notes: [...notes, ...[for (final id in master.skipped) 'Scene $id ကို ချန်ထားတယ် (တိုလွန်း / video အဆုံးကျော်)']]);
    } finally {
      for (final p in made) {
        try {
          await deleteAudio(p);
        } catch (_) {}
      }
    }
  }

  Future<void> cancel() => inner.cancel();
}
