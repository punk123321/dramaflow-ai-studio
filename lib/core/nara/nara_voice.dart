// The four Nara Mini v1 speakers and what the phone needs from a voice.json (the phoneme vocabulary and the style-row centres).
// The 256-float style rows stay in the file: the native engine reads them itself.
//
// Nara Mini v1 © Nara contributors, https://naraaudio.app — Apache License 2.0 (see third_party/nara-mini-v1/LICENSE and NOTICE).
import 'dart:convert';

enum NaraVoice {
  koBanyar('ko-banyar', 'Ko Banyar', 'ကိုဗညား', male: true),
  htetMyat('htet-myat', 'Htet Myat', 'ထက်မြတ်', male: true),
  shoon('shoon', 'Shoon', 'ရွှန်း', male: false),
  thazin('thazin', 'Thazin', 'သဇင်', male: false);

  const NaraVoice(this.id, this.name, this.burmese, {required this.male});

  /// The folder and `--voice` name used by the model repository.
  final String id;
  final String name;
  final String burmese;
  final bool male;

  String get label => '$burmese ($name)';

  static NaraVoice? fromId(String? id) {
    for (final v in values) {
      if (v.id == id || v.name == id) return v;
    }
    return null;
  }

  /// A default pair for dual-voice (main + side-kick): one male and one female voice.
  static const NaraVoice defaultMain = NaraVoice.koBanyar;
  static const NaraVoice defaultSide = NaraVoice.shoon;
}

class NaraVoiceMeta {
  const NaraVoiceMeta({required this.vocab, required this.centers, required this.sampleRate, required this.styleRows});

  final Map<String, int> vocab;
  final List<num> centers;
  final int sampleRate;
  final int styleRows;

  static NaraVoiceMeta parse(String json) {
    final m = jsonDecode(json);
    if (m is! Map) throw const FormatException('voice.json is not an object');
    final vocabRaw = m['vocab'];
    final centers = m['centers'];
    final styles = m['styles'];
    if (vocabRaw is! Map || vocabRaw.isEmpty) throw const FormatException('voice.json has no vocab');
    if (centers is! List || centers.isEmpty) throw const FormatException('voice.json has no centers');
    if (styles is! List || styles.length != centers.length) throw const FormatException('voice.json styles do not match centers');
    return NaraVoiceMeta(
      vocab: {for (final e in vocabRaw.entries) e.key as String: (e.value as num).toInt()},
      centers: centers.cast<num>(),
      sampleRate: (m['sample_rate'] as num?)?.toInt() ?? 24000,
      styleRows: styles.length,
    );
  }
}
