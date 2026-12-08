// Downloads and checks the Nara Mini v1 voices (INT8 ONNX encoder/decoder + voice.json with the vocabulary and speaker style rows)
// from https://huggingface.co/YeeNyunn/nara-mini-v1 into <app files>/models/nara_mini_v1/<voice>/ . Nothing is bundled in the APK.
//
// Nara Mini v1 © Nara contributors, https://naraaudio.app — Apache License 2.0.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/nara/nara_voice.dart';
import 'nara_tts_channel.dart';

const String kNaraRepoBase = 'https://huggingface.co/YeeNyunn/nara-mini-v1/resolve/main/';

enum NaraPhase { idle, downloading, verifying, done, error }

class NaraNotInstalledException implements Exception {
  NaraNotInstalledException(this.voice);
  final NaraVoice voice;
  @override
  String toString() => 'Offline Burmese အသံ (Nara Mini v1 — ${voice.name}) မဆွဲရသေးပါ';
}

/// Network side, replaceable in tests.
abstract class NaraDownloader {
  /// Size in bytes if the server tells (HF gives `x-linked-size` for LFS files), else null.
  Future<int?> size(Uri url);

  /// Streams [url] into [dest]; [onBytes] gets (received, total?). Throws on a non-200 answer or when [canceled] returns true.
  Future<void> fetch(Uri url, File dest, void Function(int received, int? total) onBytes, {bool Function()? canceled});

  Future<String> text(Uri url);
}

class HttpNaraDownloader implements NaraDownloader {
  HttpNaraDownloader({HttpClient? client}) : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 20));
  final HttpClient _client;

  static const _agent = 'DramaFlowAIStudio/1.1 (Nara Mini offline voice)';

  @override
  Future<int?> size(Uri url) async {
    try {
      final req = await _client.headUrl(url);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.userAgentHeader, _agent);
      final res = await req.close();
      await res.drain<void>();
      final linked = res.headers.value('x-linked-size');
      if (linked != null) return int.tryParse(linked);
      if (res.contentLength > 0) return res.contentLength;
    } catch (_) {}
    return null;
  }

  @override
  Future<void> fetch(Uri url, File dest, void Function(int received, int? total) onBytes, {bool Function()? canceled}) async {
    final req = await _client.getUrl(url);
    req.headers.set(HttpHeaders.userAgentHeader, _agent);
    final res = await req.close();
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('HTTP ${res.statusCode}', uri: url);
    }
    await dest.parent.create(recursive: true);
    final sink = dest.openWrite();
    var got = 0;
    final total = res.contentLength > 0 ? res.contentLength : null;
    try {
      await for (final chunk in res) {
        if (canceled != null && canceled()) throw const _Canceled();
        sink.add(chunk);
        got += chunk.length;
        onBytes(got, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  @override
  Future<String> text(Uri url) async {
    final req = await _client.getUrl(url);
    req.headers.set(HttpHeaders.userAgentHeader, _agent);
    final res = await req.close();
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('HTTP ${res.statusCode}', uri: url);
    }
    return utf8.decode(await res.fold<List<int>>(<int>[], (a, b) => a..addAll(b)));
  }
}

class _Canceled implements Exception {
  const _Canceled();
}

class NaraMiniModelManager extends ChangeNotifier {
  NaraMiniModelManager({
    NaraDownloader? downloader,
    Future<Directory> Function()? rootDir,
    Future<String> Function(String path)? sha256,
    this.minModelBytes = 64 * 1024,
    this.baseUrl = kNaraRepoBase,
  })  : _downloader = downloader ?? HttpNaraDownloader(),
        _rootDir = rootDir ?? _defaultRoot,
        _sha256 = sha256 ?? NaraTtsChannel.sha256;

  /// One shared manager for the screens; tests make their own.
  static final NaraMiniModelManager instance = NaraMiniModelManager();

  static const List<String> fileNames = ['encoder.onnx', 'decoder.onnx', 'voice.json'];

  final NaraDownloader _downloader;
  final Future<Directory> Function() _rootDir;
  final Future<String> Function(String path) _sha256;
  final int minModelBytes;
  final String baseUrl;

  static Future<Directory> _defaultRoot() async {
    final base = await getApplicationSupportDirectory();
    return Directory(p.join(base.path, 'models', 'nara_mini_v1'));
  }

  NaraPhase phase = NaraPhase.idle;
  double progress = 0;
  String message = '';
  Set<NaraVoice> installedVoices = {};
  bool _cancel = false;
  bool _busy = false;
  final Map<NaraVoice, NaraVoiceMeta> _meta = {};

  bool get busy => _busy;
  bool isReady(NaraVoice v) => installedVoices.contains(v);

  Future<Directory> voiceDir(NaraVoice v) async => Directory(p.join((await _rootDir()).path, v.id));

  /// All three files are there, big enough, not a Git-LFS pointer text, and voice.json parses.
  Future<bool> isInstalled(NaraVoice v) async {
    final dir = await voiceDir(v);
    for (final n in fileNames) {
      final f = File(p.join(dir.path, n));
      if (!await f.exists()) return false;
      final len = await f.length();
      if (n.endsWith('.onnx')) {
        if (len < minModelBytes || await _isLfsPointer(f)) return false;
      } else if (len < 64) {
        return false;
      }
    }
    try {
      NaraVoiceMeta.parse(await File(p.join(dir.path, 'voice.json')).readAsString());
    } catch (_) {
      return false;
    }
    return true;
  }

  static Future<bool> _isLfsPointer(File f) async {
    final raf = await f.open();
    try {
      final head = await raf.read(40);
      return utf8.decode(head, allowMalformed: true).startsWith('version https://git-lfs');
    } finally {
      await raf.close();
    }
  }

  /// Looks at the disk again. A folder that cannot be read (or no path_provider, as in widget tests) counts as "nothing installed".
  Future<void> refresh() async {
    final s = <NaraVoice>{};
    for (final v in NaraVoice.values) {
      try {
        if (await isInstalled(v)) s.add(v);
      } catch (_) {}
    }
    installedVoices = s;
    notifyListeners();
  }

  Future<NaraVoiceMeta> loadMeta(NaraVoice v) async {
    final cached = _meta[v];
    if (cached != null) return cached;
    if (!await isInstalled(v)) throw NaraNotInstalledException(v);
    final dir = await voiceDir(v);
    final m = NaraVoiceMeta.parse(await File(p.join(dir.path, 'voice.json')).readAsString());
    _meta[v] = m;
    return m;
  }

  void cancel() => _cancel = true;

  Future<void> remove(NaraVoice v) async {
    final dir = await voiceDir(v);
    if (await dir.exists()) await dir.delete(recursive: true);
    _meta.remove(v);
    await refresh();
  }

  /// Downloads the voices that are not installed yet. Never throws: the result is in [phase] / [message].
  Future<bool> download(Iterable<NaraVoice> voices) async {
    if (_busy) return false;
    _busy = true;
    _cancel = false;
    try {
      await refresh();
      final todo = voices.toSet().where((v) => !installedVoices.contains(v)).toList();
      if (todo.isEmpty) {
        _set(NaraPhase.done, 1, 'Offline Burmese အသံ ထည့်သွင်းပြီးသား ✓');
        return true;
      }
      _set(NaraPhase.downloading, 0, 'ဖိုင်စာရင်း စစ်နေတယ်…');
      final sums = await _loadSums();
      final jobs = <({NaraVoice voice, String name, int? size})>[];
      for (final v in todo) {
        for (final n in fileNames) {
          jobs.add((voice: v, name: n, size: await _downloader.size(Uri.parse('${baseUrl}onnx/${v.id}/$n'))));
        }
      }
      final known = jobs.fold<int>(0, (a, j) => a + (j.size ?? 0));
      final unknownCount = jobs.where((j) => j.size == null).length;
      var doneBytes = 0;
      var doneUnknown = 0;
      for (final j in jobs) {
        if (_cancel) throw const _Canceled();
        final rel = 'onnx/${j.voice.id}/${j.name}';
        final dir = await voiceDir(j.voice);
        final dest = File(p.join(dir.path, j.name));
        final part = File('${dest.path}.part');
        if (await part.exists()) await part.delete();
        void report(int got, int? total) {
          final size = j.size ?? total;
          double frac;
          if (known > 0) {
            frac = (doneBytes + (j.size != null ? got : 0)) / (known + 0.0);
            if (unknownCount > 0) frac = frac * 0.9 + 0.1 * (doneUnknown / unknownCount);
          } else {
            frac = (jobs.indexOf(j) + (size != null && size > 0 ? got / size : 0)) / jobs.length;
          }
          final mb = (got / 1048576).toStringAsFixed(1);
          _set(NaraPhase.downloading, frac.clamp(0.0, 0.99).toDouble(), '${j.voice.name} · ${j.name} · $mb MB');
        }

        report(0, null);
        try {
          await _downloader.fetch(Uri.parse('$baseUrl$rel'), part, report, canceled: () => _cancel);
        } on _Canceled {
          if (await part.exists()) await part.delete();
          rethrow;
        }
        _set(NaraPhase.verifying, progress, '${j.voice.name} · ${j.name} စစ်နေတယ်…');
        final len = await part.length();
        if (j.size != null && len != j.size) {
          await part.delete();
          throw Exception('${j.name}: အရွယ်အစား မကိုက်ပါ ($len / ${j.size})');
        }
        if (j.name.endsWith('.onnx') && (len < minModelBytes || await _isLfsPointer(part))) {
          await part.delete();
          throw Exception('${j.name}: model ဖိုင် မဟုတ်ပါ (LFS pointer သို့မဟုတ် သေးလွန်းတယ်)');
        }
        final want = sums[rel];
        if (want != null) {
          final got = (await _sha256(part.path)).toLowerCase();
          if (got != want) {
            await part.delete();
            throw Exception('${j.name}: SHA-256 မကိုက်ပါ — ဖိုင်ပျက်နေတယ်၊ ပြန်ဆွဲပါ');
          }
        }
        if (await dest.exists()) await dest.delete();
        await part.rename(dest.path);
        doneBytes += j.size ?? 0;
        if (j.size == null) doneUnknown++;
      }
      await refresh();
      final missing = todo.where((v) => !installedVoices.contains(v)).toList();
      if (missing.isNotEmpty) throw Exception('${missing.map((v) => v.name).join(', ')} — ဖိုင်တွေ မပြည့်စုံပါ');
      _meta.clear();
      _set(NaraPhase.done, 1, 'Offline Burmese အသံ ဆွဲပြီးပါပြီ ✓');
      return true;
    } on _Canceled {
      await refresh();
      _set(NaraPhase.idle, 0, 'ရပ်လိုက်ပါပြီ');
      return false;
    } catch (e) {
      await refresh();
      _set(NaraPhase.error, progress, _friendly(e));
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// SHA256SUMS of the repository: `<64 hex>  <path>` per line. Missing or unreadable -> no hash check (size and format checks remain).
  Future<Map<String, String>> _loadSums() async {
    try {
      return parseSums(await _downloader.text(Uri.parse('${baseUrl}SHA256SUMS')));
    } catch (_) {
      return {};
    }
  }

  @visibleForTesting
  static Map<String, String> parseSums(String text) {
    final out = <String, String>{};
    final hex = RegExp(r'^[0-9a-fA-F]{64}$');
    for (final line in const LineSplitter().convert(text)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2 || !hex.hasMatch(parts.first)) continue;
      var path = parts.sublist(1).join(' ');
      if (path.startsWith('*')) path = path.substring(1);
      if (path.startsWith('./')) path = path.substring(2);
      out[path] = parts.first.toLowerCase();
    }
    return out;
  }

  static String _friendly(Object e) {
    if (e is SocketException || e is HttpException || e is TimeoutException) {
      return 'အင်တာနက်ဖြင့် မဆွဲနိုင်ပါ (${e is HttpException ? e.message : 'ချိတ်ဆက်မှု'}) — Wi-Fi စစ်ပြီး ပြန်နှိပ်ပါ';
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  void _set(NaraPhase ph, double prog, String msg) {
    phase = ph;
    progress = prog;
    message = msg;
    notifyListeners();
  }
}
