/// The Dhamma video that is made on the phone itself (no Colab, no internet): one picture with the title and the
/// preacher's name, shown for as long as the sermon audio lasts. Pure Dart, no Flutter: sizes, names and the job that the
/// native renderer (native/RenderEngine.kt) runs.
library;

/// Shape of the finished video. 720 pixels on the shorter side (a sermon video is a still picture, so the size does not
/// cost much, and it keeps the file small).
enum DhammaShape {
  wide('16:9 (YouTube)', 1280, 720),
  tall('9:16 (TikTok / Shorts)', 720, 1280),
  square('1:1 (Facebook)', 720, 720);

  const DhammaShape(this.label, this.width, this.height);
  final String label;
  final int width;
  final int height;

  double get aspect => width / height;
  int get shortSide => width < height ? width : height;
}

/// A plain colour background (no picture needed). [top] fades into [bottom]; [accent] colours the line and the name.
class DhammaBackdrop {
  const DhammaBackdrop(this.name, this.top, this.bottom, this.accent);
  final String name;
  final int top;
  final int bottom;
  final int accent;
}

const dhammaBackdrops = <DhammaBackdrop>[
  DhammaBackdrop('ရွှေဝါ · ညဉ့်နက်', 0xFF1A1206, 0xFF3D2A0A, 0xFFFFC857),
  DhammaBackdrop('သင်္ကန်းနီ', 0xFF3A0D0D, 0xFF140404, 0xFFFFD27A),
  DhammaBackdrop('ညကောင်းကင် အပြာ', 0xFF0B1B3F, 0xFF050B1E, 0xFF9CC9FF),
  DhammaBackdrop('တောအစိမ်း', 0xFF0F2B1D, 0xFF04120B, 0xFFB6F0A8),
  DhammaBackdrop('မီးခိုးရောင်', 0xFF2A2A2E, 0xFF0C0C0E, 0xFFFFFFFF),
];

/// What is written on the picture.
class DhammaCardSpec {
  const DhammaCardSpec({
    required this.title,
    this.speaker = '',
    this.footer = '',
    this.shape = DhammaShape.wide,
    this.backdrop = 0,
    this.dim = 0.45,
  });

  final String title;
  final String speaker;
  final String footer;
  final DhammaShape shape;

  /// Index into [dhammaBackdrops] (used when no photo is chosen).
  final int backdrop;

  /// How dark the layer over a chosen photo is (0 – 0.8), so the writing can be read.
  final double dim;

  DhammaBackdrop get colours => dhammaBackdrops[backdrop.clamp(0, dhammaBackdrops.length - 1)];
}

/// A title from an audio file name: no extension, `_` and `-` become spaces, numbers like "(1)" stay.
String dhammaTitleFromFile(String fileName) {
  var s = fileName.trim();
  final dot = s.lastIndexOf('.');
  if (dot > 0 && s.length - dot <= 5) s = s.substring(0, dot);
  s = s.replaceAll(RegExp(r'[_\-]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

/// The title made safe for a file name: letters, digits and `_` only (Burmese letters are dropped), never empty.
String dhammaSlug(String title) {
  var slug = title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  if (slug.length > 24) slug = slug.substring(0, 24).replaceAll(RegExp(r'_+$'), '');
  return slug.isEmpty ? 'sermon' : slug;
}

/// A file name that is safe on every phone, with the date so a second video never replaces the first.
String dhammaFileName(String title, DateTime now) {
  String two(int n) => n < 10 ? '0$n' : '$n';
  return 'dhamma_${dhammaSlug(title)}_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
}

/// About how many bytes the file will have: the picture costs almost nothing, the sound (AAC) is most of it.
int dhammaEstimateBytes(int audioMs, {int videoKbps = 600}) {
  final kbps = videoKbps + 160; // 160 = AAC, with some room
  return (audioMs / 1000 * kbps * 1000 / 8).round();
}

/// The job for the native renderer. The picture ([imagePath], a PNG made by the app) is held for [audioMs] and the sermon
/// audio ([audioUri]) is played under it. The original audio file is only read, never changed.
Map<String, Object?> buildDhammaJob({
  required String name,
  required String imagePath,
  required String audioUri,
  required int audioMs,
  required DhammaShape shape,
  int videoKbps = 600,
}) {
  if (audioMs < 1000) throw ArgumentError('The audio is too short');
  return {
    'name': name,
    'videoUri': 'file://$imagePath',
    'stillImage': imagePath,
    'height': shape.shortSide,
    'outW': shape.width,
    'outH': shape.height,
    'aspect': shape.aspect,
    'fit': 'bars',
    // A still picture: 10 pictures per second are plenty and the encoder has far less to do for a long sermon.
    'fps': 10,
    'bitrate': videoKbps * 1000,
    'estimateBytes': dhammaEstimateBytes(audioMs, videoKbps: videoKbps),
    'originalVolume': 0.0,
    'burn': false,
    'pieces': [
      {'s': 0, 'e': audioMs, 'f': 1},
    ],
    'voiceLanes': [
      [
        {'uri': audioUri, 'off': 0, 'dur': audioMs, 'vol': 1.0},
      ],
    ],
  };
}

/// "1:02:09" or "12:09".
String dhammaDuration(int ms) {
  final s = ms ~/ 1000;
  String two(int n) => n < 10 ? '0$n' : '$n';
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}
