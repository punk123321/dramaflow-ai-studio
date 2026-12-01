/// Sound effects of the Concat "Audio FX" tab, as the export understands them.
///
/// An effect is a preset id plus a strength (-1..1). The export applies it to the original sound of a video piece (the part
/// of the timeline the operation covers). The presets are plain filters, echoes and pitch shifts written for DramaFlow, not
/// copies of Concat's own processing, and they cannot be heard in the editor's preview: they only exist in the exported
/// file. Plain Dart (the same ids are read by native/RenderEngine.kt).
library;

/// Preset ids the export can make (the Concat id without the `concat.` prefix).
const Set<String> audioFxIds = {
  'bass',
  'bright',
  'treble',
  'cathedral',
  'chipmunk',
  'deep',
  'denoise',
  'distorted',
  'echo',
  'enhance-voice',
  'hall',
  'lofi',
  'megaphone',
  'pitch',
  'plate',
  'radio',
  'robot',
  'room',
  'stadium',
  'sweet',
  'telephone',
  'underwater',
  'vinyl',
  'whisper',
};

/// Presets where only part of the Concat character is made (no crackle noise, no breath, no real noise profile ...).
const Set<String> audioFxPartial = {'vinyl', 'whisper', 'underwater', 'denoise', 'enhance-voice'};

/// The preset id for a catalogue id (`concat.bass` -> `bass`), or null when the export has no such preset.
String? audioFxIdFor(String concatId) {
  final id = concatId.startsWith('concat.') ? concatId.substring(7) : concatId;
  return audioFxIds.contains(id) ? id : null;
}

class AudioFx {
  const AudioFx(this.id, this.amount);

  final String id;

  /// -1..1. Tone and pitch presets use the sign (negative = cut / lower); the others use its size.
  final double amount;

  List<Object> toJson() => [id, amount];

  /// Null when [v] is not a valid saved effect (never throws).
  static AudioFx? fromJson(Object? v) {
    if (v is! List || v.length != 2) return null;
    final id = v[0];
    final a = v[1];
    if (id is! String || !audioFxIds.contains(id) || a is! num || !a.isFinite) return null;
    return AudioFx(id, a.toDouble().clamp(-1.0, 1.0));
  }

  @override
  bool operator ==(Object other) => other is AudioFx && other.id == id && other.amount == amount;

  @override
  int get hashCode => Object.hash(id, amount);
}

/// The effect an operation's parameters ask for (`audioFx` = preset id, `amount` = -1..1), or null when not usable.
AudioFx? audioFxFromParams(Map<String, Object?> p) {
  final id = p['audioFx'];
  final a = p['amount'];
  if (id is! String || !audioFxIds.contains(id) || a is! num || !a.isFinite) return null;
  return AudioFx(id, a.toDouble().clamp(-1.0, 1.0));
}
