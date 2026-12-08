// The Dart port of the Nara Mini v1 Burmese frontend must give exactly what the real Python frontend gives.
// test/fixtures/nara_golden.json is written by tools/nara/gen_nara_dart.py (it runs third_party/nara-mini-v1).
import 'dart:convert';
import 'dart:io';

import 'package:aistudio/core/nara/nara_frontend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final golden = jsonDecode(File('test/fixtures/nara_golden.json').readAsStringSync()) as Map<String, dynamic>;
  final voice = jsonDecode(File('test/fixtures/nara_shoon_voice.json').readAsStringSync()) as Map<String, dynamic>;
  final vocab = (voice['vocab'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
  final centers = (voice['centers'] as List).cast<num>();
  final fe = NaraFrontend.instance;
  final cases = (golden['cases'] as List).cast<Map<String, dynamic>>();

  test('golden file is sane', () {
    expect(cases.length, greaterThan(10));
    expect(vocab.length, golden['vocabSize']);
  });

  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final text = c['text'] as String;
    final name = 'sample $i: ${text.length > 24 ? text.substring(0, 24) : text}';
    test('$name — normalize + numbers', () {
      expect(NaraFrontend.normalize(text), c['normalized']);
      expect(NaraFrontend.verbalize(text), c['verbalized']);
    });
    test('$name — pieces, phonemes, tokens, style', () {
      final pieces = NaraFrontend.splitSpeech(c['verbalized'] as String);
      final want = (c['pieces'] as List).cast<Map<String, dynamic>>();
      expect(pieces, want.map((p) => p['piece']).toList());
      for (var k = 0; k < pieces.length; k++) {
        final stripped = NaraFrontend.stripLatin(pieces[k]);
        expect(stripped, want[k]['stripped']);
        final ph = stripped.isEmpty ? '' : fe.phonemize(stripped);
        expect(ph, want[k]['phonemes'], reason: 'phonemes of piece $k');
        final toks = <int>[for (final ch in ph.runes.map(String.fromCharCode)) if (vocab.containsKey(ch)) vocab[ch]!];
        expect(toks, (want[k]['tokens'] as List).cast<int>());
        if (toks.isNotEmpty) expect(NaraFrontend.styleIndexFor(toks.length, centers), want[k]['styleIndex']);
      }
    });
    test('$name — plan() agrees', () {
      final want = (c['pieces'] as List).cast<Map<String, dynamic>>().where((p) => (p['tokens'] as List).isNotEmpty).toList();
      final plan = fe.plan(text, vocab, centers);
      expect(plan.length, want.length);
      for (var k = 0; k < plan.length; k++) {
        expect(plan[k].tokens, (want[k]['tokens'] as List).cast<int>());
        expect(plan[k].styleIndex, want[k]['styleIndex']);
      }
    });
  }

  test('numbers read the way a person says them', () {
    expect(NaraFrontend.numberWords(0), 'သုည');
    expect(NaraFrontend.numberWords(10), 'ဆယ်');
    expect(NaraFrontend.verbalize('ပညာ'), 'ပညာ'); // no digits: untouched
  });

  test('English only text gives nothing to say (and does not crash)', () {
    expect(fe.plan('Hello world', vocab, centers), isEmpty);
    expect(fe.plan('   ', vocab, centers), isEmpty);
  });

  test('a piece over the token limit is split again, never longer than the context', () {
    final long = List.filled(60, 'ဒီလိုနဲ့ ကျွန်တော်တို့ ပြောပြမယ့်').join(' ');
    final plan = fe.plan(long, vocab, centers);
    expect(plan, isNotEmpty);
    for (final p in plan) {
      expect(p.tokens.length, lessThanOrEqualTo(508));
    }
  });
}
