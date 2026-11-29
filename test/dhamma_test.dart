import 'dart:convert';

import 'package:aistudio/core/dhamma.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeServerUrl', () {
    test('a tunnel address is kept; spaces, a missing scheme and a #fragment are fixed', () {
      expect(normalizeServerUrl('https://calm-fox-123.trycloudflare.com'), 'https://calm-fox-123.trycloudflare.com');
      expect(normalizeServerUrl('  https://calm-fox-123.trycloudflare.com  \n'), 'https://calm-fox-123.trycloudflare.com');
      expect(normalizeServerUrl('calm-fox-123.trycloudflare.com'), 'https://calm-fox-123.trycloudflare.com');
      expect(normalizeServerUrl('HTTPS://Calm-Fox.trycloudflare.com/#top'), 'https://calm-fox.trycloudflare.com/'); // scheme and host are lower-cased, the #fragment dropped
      expect(normalizeServerUrl('https://a.trycloudflare.com/app?x=1'), 'https://a.trycloudflare.com/app?x=1');
    });

    test('the first web address inside a sentence is used', () {
      expect(normalizeServerUrl('Your URL is https://calm-fox-123.trycloudflare.com. Open it!'), 'https://calm-fox-123.trycloudflare.com');
      expect(normalizeServerUrl('(https://a.trycloudflare.com)'), 'https://a.trycloudflare.com');
      expect(normalizeServerUrl('ok "https://a.trycloudflare.com" done'), 'https://a.trycloudflare.com');
    });

    test('plain http, other schemes, hosts without a dot, tricks and empty text are refused', () {
      for (final bad in [
        '',
        '   ',
        'http://a.trycloudflare.com',
        'ftp://a.trycloudflare.com',
        'file:///sdcard/x.html',
        'javascript:alert(1)',
        'localhost',
        'https://localhost',
        'https://user:pass@a.trycloudflare.com',
        'hello world',
        'https://',
      ]) {
        expect(normalizeServerUrl(bad), isNull, reason: bad);
      }
    });
  });

  test('tunnel and same-host checks', () {
    expect(isTunnelUrl('https://a-b.trycloudflare.com/x'), isTrue);
    expect(isTunnelUrl('https://trycloudflare.com'), isTrue);
    expect(isTunnelUrl('https://evil-trycloudflare.com'), isFalse);
    expect(isTunnelUrl('https://trycloudflare.com.evil.io'), isFalse);
    expect(isTunnelUrl('nonsense'), isFalse);
    expect(sameHost('https://a.trycloudflare.com', 'https://A.trycloudflare.com/api/x?pin=1'), isTrue);
    expect(sameHost('https://a.trycloudflare.com', 'https://b.trycloudflare.com'), isFalse);
    expect(sameHost('', ''), isFalse);
  });

  group('safeDownloadName', () {
    test('keeps a good name; folders, odd characters and control characters go', () {
      expect(safeDownloadName(suggested: 'Dhamma_Thumb_1280x720.png', mime: 'image/png'), 'Dhamma_Thumb_1280x720.png');
      expect(safeDownloadName(suggested: '../../etc/passwd'), 'passwd');
      expect(safeDownloadName(suggested: r'C:\Users\me\clip.mp4'), 'clip.mp4');
      expect(safeDownloadName(suggested: 'a:b*c?d"e<f>g|h.mp4'), 'a_b_c_d_e_f_g_h.mp4');
      expect(safeDownloadName(suggested: 'bad\nname\x00.zip'), 'bad_name_.zip');
      expect(safeDownloadName(suggested: '...hidden.mp4'), 'hidden.mp4');
      expect(safeDownloadName(suggested: 'ဓမ္မ video.mp4'), 'ဓမ္မ video.mp4');
    });

    test('empty name: the last part of the address is used and the ?pin= part never is', () {
      expect(safeDownloadName(url: 'https://a.trycloudflare.com/api/download/file/talk%201.mp4?pin=1234'), 'talk 1.mp4');
      expect(safeDownloadName(url: 'https://a.trycloudflare.com/api/download/abc123?pin=1234', mime: 'video/mp4'), 'abc123.mp4');
      expect(safeDownloadName(url: 'https://a.trycloudflare.com/', mime: 'application/zip'), 'dhamma_download.zip');
      expect(safeDownloadName(), 'dhamma_download');
      expect(safeDownloadName(url: 'https://a.trycloudflare.com/api/download/x?pin=777'), isNot(contains('777')));
    });

    test('an extension is added only when the name has none and the type is known', () {
      expect(safeDownloadName(suggested: 'bundle', mime: 'application/zip'), 'bundle.zip');
      expect(safeDownloadName(suggested: 'bundle.zip', mime: 'application/zip'), 'bundle.zip');
      expect(safeDownloadName(suggested: 'notes', mime: 'text/plain; charset=utf-8'), 'notes.txt');
      expect(safeDownloadName(suggested: 'subs', mime: 'application/x-subrip'), 'subs.srt');
      expect(safeDownloadName(suggested: 'thing', mime: 'application/x-unknown'), 'thing');
    });

    test('a very long name is shortened but keeps its extension', () {
      final n = safeDownloadName(suggested: '${'x' * 300}.mp4');
      expect(n.length, 120);
      expect(n, endsWith('.mp4'));
    });
  });

  group('parseDataUrl', () {
    test('base64 picture', () {
      final d = parseDataUrl('data:image/png;base64,${base64.encode([1, 2, 3, 250])}')!;
      expect(d.mime, 'image/png');
      expect(d.bytes, [1, 2, 3, 250]);
    });

    test('base64 with line breaks and missing padding', () {
      final raw = base64.encode(List<int>.generate(20, (i) => i));
      final broken = '${raw.substring(0, 8)}\n${raw.substring(8).replaceAll('=', '')}';
      expect(parseDataUrl('data:application/octet-stream;base64,$broken')!.bytes, List<int>.generate(20, (i) => i));
    });

    test('text (percent-encoded) and default type', () {
      final d = parseDataUrl('data:,hello%20world')!;
      expect(d.mime, 'text/plain');
      expect(utf8.decode(d.bytes), 'hello world');
    });

    test('not a data link, or damaged', () {
      expect(parseDataUrl('https://a.com/x'), isNull);
      expect(parseDataUrl('blob:https://a.com/uuid'), isNull);
      expect(parseDataUrl('data:image/png;base64'), isNull);
      expect(parseDataUrl('data:image/png;base64,@@@@'), isNull);
    });
  });

  group('parseDhammaUrlReply (the backend tells where Dhamma runs)', () {
    test('a tunnel address is taken', () {
      expect(parseDhammaUrlReply('{"url":"https://calm-fox.trycloudflare.com"}'), 'https://calm-fox.trycloudflare.com/');
      expect(parseDhammaUrlReply('{"url":" https://calm-fox.trycloudflare.com/ "}'), 'https://calm-fox.trycloudflare.com/');
    });

    test('empty (not running), damaged or odd replies give null', () {
      expect(parseDhammaUrlReply('{"url":""}'), isNull);
      expect(parseDhammaUrlReply('{}'), isNull);
      expect(parseDhammaUrlReply('{"url":5}'), isNull);
      expect(parseDhammaUrlReply('not json'), isNull);
      expect(parseDhammaUrlReply('[]'), isNull);
    });

    test('only the free tunnel is taken over, never another host or plain http', () {
      expect(parseDhammaUrlReply('{"url":"https://evil.com/x"}'), isNull);
      expect(parseDhammaUrlReply('{"url":"https://evil-trycloudflare.com"}'), isNull);
      expect(parseDhammaUrlReply('{"url":"http://calm-fox.trycloudflare.com"}'), isNull);
    });
  });

  test('the page script only remembers the download name (it draws nothing)', () {
    expect(dhammaPageScript, contains('__dfDownloadName'));
    expect(dhammaPageScript, contains('HTMLAnchorElement.prototype.click'));
    expect(dhammaPageScript, isNot(contains('innerHTML')));
    expect(dhammaPageScript, isNot(contains('createElement')));
  });
}
