// Burmese text -> phoneme characters for Nara Mini v1, on the phone (no Python, no eSpeak).
//
// Derived from the Nara Mini v1 frontend (g2p_my.py, char_map.py, my_numbers.py, nara_frontend.py and synthesize.py's
// split_speech), (c) Nara contributors, https://naraaudio.app, Apache License 2.0 — see third_party/nara-mini-v1/LICENSE
// and NOTICE. Changes: translated from Python to Dart; English words and romanised names are NOT spoken offline (the
// original needs misaki + eSpeak, which are not available on a phone), so Latin runs are dropped before G2P;
// pieces whose phonemes exceed the model's 508-token context are split again instead of raising an error.
//
// Whether this port matches the Python original is checked by test/nara_frontend_test.dart against
// test/fixtures/nara_golden.json, which tools/nara/gen_nara_dart.py produces by running the real Python frontend.
import 'nara_data.dart';
import 'nara_tables.dart';

const String _aw = '\u{e001}'; // private-use stand-in for "ော်" / "ေါ်" (as in the original)
const String _asat = '\u{103a}';

bool _isCons(String ch) {
  if (ch.isEmpty) return false;
  final c = ch.codeUnitAt(0);
  return ch.length == 1 && c >= 0x1000 && c <= 0x1021;
}

bool _isIndep(String ch) {
  if (ch.length != 1) return false;
  final c = ch.codeUnitAt(0);
  return (c >= 0x1023 && c <= 0x1027) || c == 0x1029 || c == 0x102a;
}

bool _isConsOrIndep(String ch) => _isCons(ch) || _isIndep(ch);

/// Code points of [s] as separate strings (Python iterates code points; Dart strings are UTF-16).
List<String> _cps(String s) => s.runes.map(String.fromCharCode).toList();

/// Python's str.startswith(prefix, i) on code-point lists.
bool _startsWithAt(List<String> text, List<String> key, int i) {
  if (i + key.length > text.length) return false;
  for (var k = 0; k < key.length; k++) {
    if (text[i + k] != key[k]) return false;
  }
  return true;
}

class NaraSyllableError implements Exception {
  final String syllable;
  NaraSyllableError(this.syllable);
  @override
  String toString() => 'NaraSyllableError($syllable)';
}

/// One passage ready for the model: phoneme token ids (without the 0 padding) and the style row to use.
class NaraPiece {
  final String text;
  final String phonemes;
  final List<int> tokens;
  final int styleIndex;
  const NaraPiece(this.text, this.phonemes, this.tokens, this.styleIndex);
}

class NaraFrontend {
  NaraFrontend._() {
    for (final e in kNaraLexiconRaw) {
      final k = _normalizeKey(e[0]);
      _lex[k] = e[1]; // later duplicates replace the value, the position of the first stays (Python dict)
    }
    final keys = _lex.keys.toList();
    final order = <String, int>{for (var i = 0; i < keys.length; i++) keys[i]: i};
    // Python: sorted(lex, key=len, reverse=True) is stable -> longest first, ties in insertion order.
    keys.sort((a, b) {
      final d = _cps(b).length - _cps(a).length;
      return d != 0 ? d : order[a]!.compareTo(order[b]!);
    });
    _keys = keys;
    _keyCps = {for (final k in keys) k: _cps(k)};
    for (final r in kNaraMinedRaw) {
      (r[0] == 'voicing' ? _minedVoice : _minedSchwa).add('${r[1]}\u0000${r[2]}');
    }
  }

  static final NaraFrontend instance = NaraFrontend._();

  final Map<String, String> _lex = {};
  late final List<String> _keys;
  late final Map<String, List<String>> _keyCps;
  final Set<String> _minedVoice = {};
  final Set<String> _minedSchwa = {};

  // ------------------------------------------------------------------ normalize
  static String _normalizeKey(String k) =>
      normalize(k).replaceAll('\u{1031}\u{102c}\u{103a}', _aw).replaceAll('\u{1031}\u{102b}\u{103a}', _aw);

  static final RegExp _stack = RegExp('([\u{1000}-\u{1021}])\u{1039}');

  static String normalize(String text) {
    text = text.replaceAll('\u{200b}', '').replaceAll('\u{feff}', '');
    text = text.replaceAll('\u{1037}\u{103a}', '\u{103a}\u{1037}');
    text = text.replaceAll('\u{101e}\u{103c}\u{1031}\u{102c}\u{103a}', '\u{102a}');
    text = text.replaceAll('\u{101e}\u{103c}', '\u{1029}');
    for (final p in kNaraIndepToA) {
      text = text.replaceAll(p[0], p[1]);
    }
    text = text.replaceAll(kNaraKinzi, '\u{1004}\u{103a}');
    text = text.replaceAllMapped(_stack, (m) => '${m[1]}\u{103a}');
    text = text.replaceAll('\u{103f}', '\u{101e}\u{103a}\u{101e}');
    text = text.replaceAll('\u{104e}\u{1004}\u{103a}\u{1038}', '\u{101c}\u{100a}\u{103a}\u{1038}\u{1000}\u{1031}\u{102c}\u{1004}\u{103a}\u{1038}');
    text = text
        .replaceAll('\u{104c}', '\u{1014}\u{103e}\u{102d}\u{102f}\u{1000}\u{103a}')
        .replaceAll('\u{104d}', '\u{101b}\u{103d}\u{1031}\u{1037}')
        .replaceAll('\u{104f}', '\u{1021}\u{102d}');
    return text;
  }

  // ------------------------------------------------------------------ syllables
  static const String _vowelSigns = '\u{102b}\u{102c}\u{102d}\u{102e}\u{102f}\u{1030}\u{1031}\u{1032}\u{1036}\u{1037}\u{1038}\u{103a}\u{103b}\u{103c}\u{103d}\u{103e}$_aw';
  static final RegExp _latinRunSyl = RegExp(r"[A-Za-z][A-Za-z']*");

  static List<String> splitSyllables(String text) {
    final cps = _cps(text);
    final out = <String>[];
    var cur = '';
    var i = 0;
    final n = cps.length;
    while (i < n) {
      final ch = cps[i];
      if (_isConsOrIndep(ch)) {
        final isFinal = i + 1 < n && cps[i + 1] == _asat;
        if (cur.isNotEmpty && !isFinal) {
          out.add(cur);
          cur = ch;
        } else {
          cur += ch;
        }
        i++;
      } else if (ch.length == 1 && _vowelSigns.contains(ch)) {
        cur += ch;
        i++;
      } else {
        if (cur.isNotEmpty) {
          out.add(cur);
          cur = '';
        }
        // a Latin run (the Python version matches at i; kept for fidelity even though Latin is stripped upstream)
        final rest = cps.sublist(i).join();
        final m = _latinRunSyl.matchAsPrefix(rest);
        if (m != null) {
          out.add(m.group(0)!);
          i += _cps(m.group(0)!).length;
          continue;
        }
        out.add(ch);
        i++;
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  static String? _finalClass(String c) {
    if (kNaraFK.contains(c)) return 'F_K';
    if (kNaraFS.contains(c)) return 'F_S';
    if (kNaraFT.contains(c)) return 'F_T';
    if (kNaraFN.contains(c)) return 'F_N';
    if (kNaraFNg.contains(c)) return 'F_NG';
    if (kNaraFNy.contains(c)) return 'F_NY';
    return null;
  }

  static final RegExp _syl = RegExp(
      '^([\u{1000}-\u{1021}])([\u{103b}\u{103c}\u{103d}\u{103e}]*)([\u{102b}\u{102c}\u{102d}\u{102e}\u{102f}\u{1030}\u{1031}\u{1032}]*)(?:([\u{1000}-\u{1021}])\u{103a})?(\u{1036}?)(\u{1037}?)(\u{1038}?)(\u{1037}?)\$');
  static const String _vowelOrder = '\u{1031}\u{102d}\u{102e}\u{102f}\u{1030}\u{102c}\u{1032}';

  static String parseSyllable(String s) {
    final ind = kNaraIndepSyl[s];
    if (ind != null) return '${ind[0]}-${ind[1]}-${ind[2]}';
    final m = _syl.firstMatch(s);
    if (m == null) throw NaraSyllableError(s);
    final base = m[1]!;
    final meds = m[2]!;
    var vows = m[3]!;
    final fin = m[4] ?? '';
    final anusvara = m[5] ?? '';
    final dot = (m[6] ?? '').isNotEmpty ? m[6]! : (m[8] ?? '');
    final visarga = m[7] ?? '';
    var onset = kNaraOnset[base]!;
    var medial = '';
    if (meds.contains('\u{103e}')) onset = kNaraAspirate[onset] ?? onset;
    if (meds.contains('\u{103b}') || meds.contains('\u{103c}')) {
      if (kNaraVelarPal.containsKey(onset)) {
        onset = kNaraVelarPal[onset]!;
      } else if (onset == '\u{14b}') {
        onset = '\u{272}';
      } else if (onset == '\u{283}' || onset == 'j') {
        // unchanged
      } else {
        medial = 'j';
      }
    }
    var hasW = meds.contains('\u{103d}');
    vows = vows.replaceAll('\u{102b}', '\u{102c}');
    final vl = vows.split('');
    // stable sort by position in the order string (find() returns -1 for unknown characters)
    final idx = <int>[for (var i = 0; i < vl.length; i++) i];
    idx.sort((a, b) {
      final d = _vowelOrder.indexOf(vl[a]).compareTo(_vowelOrder.indexOf(vl[b]));
      return d != 0 ? d : a.compareTo(b);
    });
    final vkey = idx.map((i) => vl[i]).join();
    String rhyme;
    String? tone;
    if (fin.isNotEmpty || anusvara.isNotEmpty) {
      final fc = anusvara.isNotEmpty ? 'F_N' : _finalClass(fin);
      if (fin.isNotEmpty && fin == '\u{101a}') {
        if (vkey == '\u{102d}\u{102f}') {
          rhyme = 'o';
        } else {
          rhyme = '\u{25b}';
        }
        tone = '\u{2e7}';
      } else if (fin.isNotEmpty && '\u{101c}\u{101f}'.contains(fin)) {
        final v = kNaraVowel[vkey];
        if (v == null) throw NaraSyllableError(s);
        rhyme = v[0];
        tone = '\u{2e7}';
      } else if (fin.isNotEmpty && fin == '\u{100a}') {
        rhyme = vkey == '\u{1031}' ? '\u{25b}' : 'e';
        tone = '\u{2e7}';
      } else if (fc != null) {
        final wkey = (hasW && kNaraRhymeClosed.containsKey('\u{103d}|$fc') && vkey.isEmpty) ? '\u{103d}' : vkey;
        if (wkey == '\u{103d}') hasW = false;
        final r = kNaraRhymeClosed['$wkey|$fc'];
        if (r == null) throw NaraSyllableError(s);
        rhyme = r;
        if (base == '\u{101d}' && vkey.isEmpty) {
          if (rhyme == 'a\u{294}') rhyme = '\u{28a}\u{294}';
          if (rhyme == 'a\u{274}') rhyme = '\u{28a}\u{274}';
        }
        tone = rhyme.endsWith('\u{294}') ? null : '\u{2e7}';
      } else {
        throw NaraSyllableError(s);
      }
    } else {
      final v = kNaraVowel[vkey];
      if (v == null) throw NaraSyllableError(s);
      rhyme = v[0];
      tone = v[1];
    }
    if (tone != null) {
      if (visarga.isNotEmpty) {
        tone = '\u{2e5}';
      } else if (dot.isNotEmpty) {
        tone = '\u{2c0}';
      }
    }
    final parts = <String>[onset];
    if (hasW) medial = medial.isNotEmpty ? '${medial}w' : 'w';
    if (medial.isNotEmpty) parts.add(medial);
    parts.add(rhyme);
    if (tone != null) parts.add(tone);
    return parts.join('-');
  }

  // ------------------------------------------------------------------ mined rules
  static const Set<String> _tones = {'\u{2c0}', '\u{2e5}', '\u{2e7}', '\u{2e9}', '\u{2e8}', '\u{2e6}'};

  static bool _listEq(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static List<String> _slice(List<String> l, int a, int b) => l.sublist(a.clamp(0, l.length).toInt(), b.clamp(0, l.length).toInt());

  static bool _titReduces(List<String> chunk, int i) {
    final nxt = chunk[i + 1];
    if (kNaraClassifiers.contains(nxt)) return true;
    if (i > 0) {
      final big = [chunk[i - 1], chunk[i]];
      if (_listEq(_slice(chunk, i + 1, i + 3), big)) return false;
      if (i >= 3 && _listEq(_slice(chunk, i - 3, i - 1), big)) return false;
      if (chunk[i - 1] == nxt) return false;
    }
    return true;
  }

  List<String?> _applyMined(List<String> chunk, List<String?> parses) {
    final out = List<String?>.from(parses);
    for (var i = 0; i < chunk.length; i++) {
      final syl = chunk[i];
      final p = out[i];
      if (p == null) continue;
      final parts = p.split('-');
      if (syl == '\u{1010}\u{1005}\u{103a}' && i + 1 < chunk.length && _titReduces(chunk, i)) {
        out[i] = 't-\u{259}';
        continue;
      }
      if (i > 0 && _minedVoice.contains('${chunk[i - 1]}\u0000$syl') && kNaraVoiceMap.containsKey(parts[0])) {
        parts[0] = kNaraVoiceMap[parts[0]]!;
        out[i] = parts.join('-');
      }
      if (i + 1 < chunk.length && _minedSchwa.contains('${chunk[i + 1]}\u0000$syl')) {
        out[i] = '${parts[0]}-\u{259}';
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ g2p
  static const String _midSyl = '\u{102b}\u{102c}\u{102d}\u{102e}\u{102f}\u{1030}\u{1031}\u{1032}\u{1036}\u{1037}\u{1038}\u{103a}\u{103b}\u{103c}\u{103d}\u{103e}';
  static final RegExp _enTok = RegExp('[A-Za-z\u{e6}\u{f0}\u{3b8}\u{14b}\u{292}\u{250}-\u{2af}\u{1d7b}\u{2c8}\u{2cc}\u{2d0}]');
  static bool _isEn(String tok) => !tok.contains('-') && _enTok.hasMatch(tok);
  static const Set<String> _marks = {',', '.', '?', '!'};

  /// Phoneme string (space separated syllable parses), as Python's g2p(); syllables the rules cannot parse are dropped.
  String g2p(String input) {
    var text = normalize(input);
    text = text.replaceAll('\u{1031}\u{102c}\u{103a}', _aw).replaceAll('\u{1031}\u{102b}\u{103a}', _aw);
    final cps = _cps(text);
    final out = <String>[];
    final chunks = <(bool, String)>[]; // (isPhon, value)
    var i = 0;
    final n = cps.length;
    while (i < n) {
      String? hit;
      for (final k in _keys) {
        final kc = _keyCps[k]!;
        if (kc.isEmpty || !_startsWithAt(cps, kc, i)) continue;
        final j = i + kc.length;
        if (j < n && _midSyl.contains(cps[j]) && cps[j].length == 1) continue;
        hit = k;
        break;
      }
      if (hit != null) {
        chunks.add((true, _lex[hit]!));
        i += _keyCps[hit]!.length;
      } else {
        chunks.add((false, cps[i]));
        i++;
      }
    }

    void flush(String buf) {
      final syls = splitSyllables(buf);
      final runsyl = <String>[];
      void closeRun() {
        if (runsyl.isEmpty) return;
        final parses = <String?>[];
        for (final s in runsyl) {
          try {
            if (s == _aw) {
              parses.add('\u{294}-\u{254}-\u{2e7}');
            } else if (s.contains(_aw)) {
              final p = parseSyllable(s.replaceAll(_aw, '\u{1031}\u{102c}'));
              parses.add(p.replaceFirst(RegExp('\u{254}-\u{2e5}\$'), '\u{254}-\u{2e7}'));
            } else {
              parses.add(parseSyllable(s));
            }
          } on NaraSyllableError {
            parses.add(null);
          }
        }
        for (final p in _applyMined(runsyl, parses)) {
          if (p != null) out.add(p);
        }
        runsyl.clear();
      }

      for (final syl in syls) {
        final first = _cps(syl).first;
        if (_isConsOrIndep(first) || syl.contains(_aw)) {
          runsyl.add(syl);
        } else {
          closeRun();
          final pu = kNaraPunct[syl];
          if (pu != null) {
            out.add(pu);
          } else if (syl.trim().isNotEmpty) {
            out.add(syl);
          } else {
            out.add(' ');
          }
        }
      }
      closeRun();
    }

    final buf = StringBuffer();
    for (final c in chunks) {
      if (!c.$1) {
        buf.write(c.$2);
      } else {
        if (buf.isNotEmpty) {
          flush(buf.toString());
          buf.clear();
        }
        out.add(c.$2);
      }
    }
    if (buf.isNotEmpty) flush(buf.toString());

    final merged = <String>[];
    for (var idx = 0; idx < out.length; idx++) {
      final tok = out[idx];
      if (tok == ' ') {
        String? nxt;
        for (var q = idx + 1; q < out.length; q++) {
          if (out[q] != ' ') {
            nxt = out[q];
            break;
          }
        }
        if (merged.isNotEmpty && !_marks.contains(merged.last) && !_isEn(merged.last) && (nxt == null || !_isEn(nxt))) {
          merged.add(',');
        }
      } else if (_marks.contains(tok)) {
        if (merged.isNotEmpty && merged.last == ',') {
          merged[merged.length - 1] = tok;
        } else if (merged.isNotEmpty && (merged.last == '.' || merged.last == '?' || merged.last == '!')) {
          if (tok != merged.last) merged.add(tok);
        } else {
          merged.add(tok);
        }
      } else {
        merged.add(tok);
      }
    }
    while (merged.isNotEmpty && merged.last == ',') {
      merged.removeLast();
    }
    while (merged.isNotEmpty && _marks.contains(merged.first)) {
      merged.removeAt(0);
    }
    return merged.join(' ');
  }

  // ------------------------------------------------------------------ phonemize (syllable parses -> model characters)
  static List<String>? _sylToChars(String syl) {
    final parts = syl.split('-');
    final last = parts.last;
    final hasTone = last == '\u{2e7}' || last == '\u{2e5}' || last == '\u{2c0}';
    final core = hasTone ? parts.sublist(0, parts.length - 1) : parts;
    if (core.isEmpty) return null;
    final onset = core.first;
    final meds = core.length > 2 ? core.sublist(1, core.length - 1) : <String>[];
    final rhyme = core.last;
    final c0 = kNaraCharMap[onset];
    if (c0 == null) return null;
    final out = <String>[c0];
    for (final m in meds) {
      final c = kNaraCharMap[m];
      if (c == null) return null;
      out.add(c);
    }
    final rs = kNaraRhymeSplit[rhyme];
    if (rs == null) return null;
    for (final c in rs) {
      out.add(kNaraCharMap[c] ?? c);
    }
    if (hasTone) {
      final t = kNaraCharMap[last];
      if (t == null) return null;
      out.add(t);
    }
    return out;
  }

  /// Python's phonemize(): the string of single model characters, syllables separated by spaces.
  String phonemize(String text) {
    final phon = g2p(text);
    final out = <String>[];
    for (final tok in phon.split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
      if (_marks.contains(tok)) {
        out.add(tok);
      } else if (tok.contains('-') || kNaraRhymeSplit.containsKey(tok)) {
        if (tok.contains('-')) {
          final c = _sylToChars(tok);
          if (c != null) out.add(c.join());
        } else {
          out.add(tok);
        }
      } else if (_enTok.hasMatch(tok)) {
        out.add(tok);
      }
      // anything else would hit a KeyError in the original and is skipped
    }
    return out.join(' ');
  }

  // ------------------------------------------------------------------ numbers (my_numbers.py)
  static const String _d = '[0-9\u{1040}-\u{1049}]';
  static final RegExp _waRun = RegExp('(?:[\u{1040}-\u{1049}]|\u{101d}(?![\u{102b}-\u{103e}]))+');
  static final RegExp _num = RegExp('(?<n>$_d{1,3}(?:,$_d{3})+|$_d+)(?:\\.(?<frac>$_d+))?(?<k>[kK](?![A-Za-z]))?(?<pct>\\s?%)?'
      '(?<cur>\\s?(?:Ks|KS|ks|MMK|mmk|Kyats?|kyats?)(?![\\p{L}\\p{N}_]))?', unicode: true);

  static String _toAscii(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      b.writeCharCode(r >= 0x1040 && r <= 0x1049 ? 0x30 + (r - 0x1040) : r);
    }
    return b.toString();
  }

  static String _belowLakh(int n) {
    final s = n.toString();
    final parts = <(int, int)>[];
    for (var i = 0; i < s.length; i++) {
      final d = int.parse(s[i]);
      final place = s.length - 1 - i;
      if (d != 0) parts.add((d, place));
    }
    final words = StringBuffer();
    for (var j = 0; j < parts.length; j++) {
      final d = parts[j].$1;
      final place = parts[j].$2;
      if (place == 0) {
        words.write(kNaraDigits[d]);
        continue;
      }
      var unit = kNaraPlaces[place]!;
      if (j < parts.length - 1) unit = kNaraCreaky[unit] ?? unit;
      final lead = (d == 1 && place == 1 && j == 0) ? '' : kNaraDigits[d];
      words.write('$lead$unit');
    }
    return words.toString();
  }

  static String numberWords(int n) {
    if (n == 0) return kNaraDigits[0];
    if (n < 100000) return _belowLakh(n);
    final lakhs = n ~/ 100000;
    final rest = n % 100000;
    return numberWords(lakhs) + kNaraLakh + (rest != 0 ? _belowLakh(rest) : '');
  }

  static String _digitByDigit(String s) => s.split('').map((c) => kNaraDigits[int.parse(c)]).join(' ');

  static String verbalize(String text) {
    if (!RegExp(_d).hasMatch(text)) return text;
    text = text.replaceAllMapped(_waRun, (m) {
      final g = m[0]!;
      return RegExp('[\u{1040}-\u{1049}]').hasMatch(g) ? g.replaceAll('\u{101d}', '\u{1040}') : g;
    });
    text = text.replaceAllMapped(_num, (m) {
      final raw = _toAscii(m.namedGroup('n')!).replaceAll(',', '');
      final frac = m.namedGroup('frac');
      String out;
      if ((raw.length > 1 && raw[0] == '0' && frac == null) || raw.length > 10) {
        out = _digitByDigit(raw);
      } else {
        var n = int.parse(raw);
        if (m.namedGroup('k') != null) n *= 1000;
        out = numberWords(n);
        if (frac != null) out += kNaraDecimal + _digitByDigit(_toAscii(frac));
      }
      if (m.namedGroup('pct') != null) out += kNaraPercent;
      if (m.namedGroup('cur') != null) out += kNaraKyat;
      return ' $out ';
    });
    text = text.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    text = text.replaceAll(RegExp(' (?=[!?.,\u{104b}\u{104a}])'), '');
    return text.trim();
  }

  // ------------------------------------------------------------------ split_speech (synthesize.py)
  static List<String> _splitAfter(String text, String terminators) {
    // Python: re.split(r'(?<=[terminators])\s*', text); empty pieces are dropped by the caller anyway.
    final out = <String>[];
    final cps = _cps(text);
    var start = 0;
    var i = 0;
    while (i < cps.length) {
      if (terminators.contains(cps[i]) && cps[i].length == 1) {
        out.add(cps.sublist(start, i + 1).join());
        var j = i + 1;
        while (j < cps.length && cps[j].trim().isEmpty) {
          j++;
        }
        start = j;
        i = j;
      } else {
        i++;
      }
    }
    if (start < cps.length) out.add(cps.sublist(start).join());
    return out;
  }

  static List<String> splitSpeech(String text, {int limit = 200}) {
    final units = <String>[];
    for (final sentence in _splitAfter(text, '\u{104b}!?\u{2026}\n')) {
      for (var clause in _splitAfter(sentence, '\u{104a}')) {
        while (clause.length > limit) {
          var cut = clause.lastIndexOf(' ', limit - 1);
          if (cut <= 0) cut = limit;
          units.add(clause.substring(0, cut));
          clause = clause.substring(cut).trim();
        }
        if (clause.trim().isNotEmpty) units.add(clause.trim());
      }
    }
    final pieces = <String>[];
    var current = '';
    for (final unit in units) {
      if (current.isNotEmpty && current.length + 1 + unit.length > limit) {
        pieces.add(current);
        current = unit;
      } else {
        current = '$current $unit'.trim();
      }
    }
    if (current.isNotEmpty) pieces.add(current);
    return pieces;
  }

  // ------------------------------------------------------------------ the whole plan
  static final RegExp _latinRun = RegExp(r"[A-Za-z][A-Za-z'\-. ]*[A-Za-z]|[A-Za-z]");

  /// English words are dropped (no on-device English G2P).
  static String stripLatin(String s) => s.replaceAll(_latinRun, ' ').replaceAll(RegExp('  +'), ' ').trim();

  /// Number words, pieces of <= 200 characters, phonemes, token ids and the style row for each piece.
  /// [vocab] maps a model character to its id, [centers] picks the style row by token count (nearest centre).
  /// Pieces that give no phonemes are skipped; pieces over [maxTokens] are split again.
  List<NaraPiece> plan(String text, Map<String, int> vocab, List<num> centers, {int maxTokens = 508}) {
    final out = <NaraPiece>[];
    void add(String piece, int limit) {
      final s = stripLatin(piece);
      if (s.isEmpty) return;
      final ph = phonemize(s);
      final toks = <int>[for (final c in _cps(ph)) if (vocab.containsKey(c)) vocab[c]!];
      if (toks.isEmpty) return;
      if (toks.length > maxTokens) {
        if (limit <= 20) return; // cannot be split any more: skip rather than crash
        for (final p in splitSpeech(piece, limit: limit ~/ 2)) {
          add(p, limit ~/ 2);
        }
        return;
      }
      out.add(NaraPiece(piece, ph, toks, styleIndexFor(toks.length, centers)));
    }

    for (final p in splitSpeech(verbalize(text))) {
      add(p, 200);
    }
    return out;
  }

  /// numpy argmin(|centers - n|): the first nearest one.
  static int styleIndexFor(int n, List<num> centers) {
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < centers.length; i++) {
      final d = (centers[i] - n).abs().toDouble();
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }
}
