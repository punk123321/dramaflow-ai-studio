import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Cache key for a timeline thumbnail filmstrip.
@immutable
class StripKey {
  const StripKey({
    required this.filePath,
    required this.fromSec,
    required this.toSec,
    required this.count,
    required this.heightPx,
  });

  final String filePath;
  final double fromSec;
  final double toSec;
  final int count;
  final int heightPx;

  String get rangeId => '$filePath|$fromSec|$toSec|$heightPx';

  @override
  bool operator ==(Object other) =>
      other is StripKey &&
      other.filePath == filePath &&
      other.fromSec == fromSec &&
      other.toSec == toSec &&
      other.count == count &&
      other.heightPx == heightPx;

  @override
  int get hashCode => Object.hash(filePath, fromSec, toSec, count, heightPx);
}

/// Non-blocking LRU cache for timeline filmstrips and audio waveform peaks,
/// ported from Concat's `MediaCache.kt`.
///
/// UI drawing code calls [getStrip] or [getPeaks] synchronously:
/// - On a hit, returns immediately.
/// - On a miss, schedules a background fetch (rate-limited by [maxConcurrent])
///   and returns a fallback strip if available, calling [notifyListeners] once ready.
class MediaCache extends ChangeNotifier {
  MediaCache({
    this.maxStripEntries = 48,
    this.maxPeakEntries = 32,
    this.maxConcurrent = 2,
  });

  final int maxStripEntries;
  final int maxPeakEntries;
  final int maxConcurrent;

  final LinkedHashMap<StripKey, List<Uint8List>> _strips = LinkedHashMap();
  final Map<String, List<Uint8List>> _fallbackByRange = {};
  final Set<StripKey> _inFlightStrips = {};

  final LinkedHashMap<String, List<double>> _peaks = LinkedHashMap();
  final Set<String> _inFlightPeaks = {};

  int _activeJobs = 0;
  bool _disposed = false;
  final Queue<Completer<void>> _waiters = Queue();

  Future<void> _acquire() async {
    if (_activeJobs < maxConcurrent) {
      _activeJobs++;
      return;
    }
    final c = Completer<void>();
    _waiters.addLast(c);
    await c.future;
  }

  void _release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete();
    } else {
      _activeJobs = (_activeJobs - 1).clamp(0, maxConcurrent);
    }
  }

  /// Non-blocking filmstrip lookup. Returns exact match, fallback for the same
  /// time range, or `null` while loading in the background.
  List<Uint8List>? getStrip(
    StripKey key,
    Future<List<Uint8List>> Function(StripKey key) loader,
  ) {
    final hit = _strips.remove(key);
    if (hit != null) {
      _strips[key] = hit; // refresh LRU order
      return hit;
    }

    if (!_inFlightStrips.contains(key)) {
      _inFlightStrips.add(key);
      _fetchStrip(key, loader);
    }
    return _fallbackByRange[key.rangeId];
  }

  Future<void> _fetchStrip(
    StripKey key,
    Future<List<Uint8List>> Function(StripKey key) loader,
  ) async {
    await _acquire();
    try {
      final frames = await loader(key);
      if (frames.isNotEmpty) {
        _strips[key] = frames;
        _fallbackByRange[key.rangeId] = frames;
        while (_strips.length > maxStripEntries) {
          _strips.remove(_strips.keys.first);
        }
        if (!_disposed) notifyListeners();
      }
    } catch (_) {
      // Swallow decode failures so timeline drawing never crashes
    } finally {
      _inFlightStrips.remove(key);
      _release();
    }
  }

  /// Non-blocking audio waveform peaks lookup (`0.0..1.0` normalized values).
  List<double>? getPeaks(
    String filePath,
    Future<List<double>> Function(String filePath) loader,
  ) {
    final hit = _peaks.remove(filePath);
    if (hit != null) {
      _peaks[filePath] = hit;
      return hit;
    }

    if (!_inFlightPeaks.contains(filePath)) {
      _inFlightPeaks.add(filePath);
      _fetchPeaks(filePath, loader);
    }
    return null;
  }

  Future<void> _fetchPeaks(
    String filePath,
    Future<List<double>> Function(String filePath) loader,
  ) async {
    await _acquire();
    try {
      final data = await loader(filePath);
      if (data.isNotEmpty) {
        _peaks[filePath] = data;
        while (_peaks.length > maxPeakEntries) {
          _peaks.remove(_peaks.keys.first);
        }
        if (!_disposed) notifyListeners();
      }
    } catch (_) {
      // Ignore waveform decode errors
    } finally {
      _inFlightPeaks.remove(filePath);
      _release();
    }
  }

  void clearAll() {
    _strips.clear();
    _fallbackByRange.clear();
    _peaks.clear();
    if (!_disposed) notifyListeners();
  }

  /// Evict cached strips & peaks for a single removed/replaced media file.
  void evictFile(String filePath) {
    _strips.removeWhere((k, _) => k.filePath == filePath);
    _fallbackByRange.removeWhere((k, _) => k.startsWith('$filePath|'));
    _peaks.remove(filePath);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _strips.clear();
    _fallbackByRange.clear();
    _peaks.clear();
    super.dispose();
  }
}
