import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Live visual & audio preview state computed from any Concat effect ID
/// and intensity (-100..+100) so the preview in DramaFlow responds to all
/// 154 Concat packages in real time.
@immutable
class ConcatPreviewState {
  const ConcatPreviewState({
    required this.effectId,
    required this.kind,
    required this.intensityPct,
    this.blurSigma = 0.0,
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
    this.rotationDeg = 0.0,
    this.flipH = false,
    this.flipV = false,
    this.tintColor,
    this.tintAlpha = 0.0,
    this.colorMatrix,
    this.audioGain = 1.0,
    this.audioLabel = '',
  });

  final String effectId;
  final String kind;
  final double intensityPct;
  final double blurSigma;
  final double zoom;
  final double panX;
  final double panY;
  final double rotationDeg;
  final bool flipH;
  final bool flipV;
  final Color? tintColor;
  final double tintAlpha;
  final List<double>? colorMatrix;
  final double audioGain;
  final String audioLabel;
}

abstract final class ConcatEffectEngine {
  static const List<double> _identityMatrix = <double>[
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ];

  /// Computes a 4x5 RGBA color matrix from brightness, contrast, and saturation.
  static List<double> buildColorMatrix({
    double brightness = 0.0,
    double contrast = 1.0,
    double saturation = 1.0,
    double rScale = 1.0,
    double gScale = 1.0,
    double bScale = 1.0,
  }) {
    final invSat = 1.0 - saturation;
    const rLum = 0.2126;
    const gLum = 0.7152;
    const bLum = 0.0722;

    final rRow0 = (invSat * rLum + saturation) * contrast * rScale;
    final rRow1 = invSat * gLum * contrast * rScale;
    final rRow2 = invSat * bLum * contrast * rScale;

    final gRow0 = invSat * rLum * contrast * gScale;
    final gRow1 = (invSat * gLum + saturation) * contrast * gScale;
    final gRow2 = invSat * bLum * contrast * gScale;

    final bRow0 = invSat * rLum * contrast * bScale;
    final bRow1 = invSat * gLum * contrast * bScale;
    final bRow2 = (invSat * bLum + saturation) * contrast * bScale;

    final offset = brightness * 255.0;
    return <double>[
      rRow0, rRow1, rRow2, 0, offset,
      gRow0, gRow1, gRow2, 0, offset,
      bRow0, bRow1, bRow2, 0, offset,
      0, 0, 0, 1, 0,
    ];
  }

  /// Evaluates any Concat package ID (`concat.*`) at `posMs` with `intensityPct` (-100..100).
  static ConcatPreviewState evaluate({
    required String effectId,
    required String kind,
    required double intensityPct,
    required int posMs,
  }) {
    final signed = (intensityPct / 100.0).clamp(-1.0, 1.0);
    final mag = signed.abs();
    final tSec = posMs / 1000.0;

    if (kind == 'audio') {
      final gain = (1.0 + signed * 0.85).clamp(0.1, 2.5);
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        audioGain: gain,
        audioLabel: '$effectId (${gain.toStringAsFixed(2)}x)',
      );
    }

    // Shake / Pulse / Beat / Zoom / Spin / Mirror effects
    if (effectId.contains('shake') || effectId.contains('pulse') || effectId.contains('impact') || effectId.contains('glitch')) {
      final freq = effectId.contains('beat') ? 4.0 : 9.0;
      final wave = math.sin(tSec * freq * math.pi * 2.0) * mag;
      final zoom = effectId.contains('zoom') || effectId.contains('pulse')
          ? (1.0 + mag * 0.25 * (0.5 + 0.5 * math.cos(tSec * freq * math.pi * 2.0))).clamp(0.8, 2.5)
          : (1.0 + mag * 0.08).clamp(0.8, 2.0);
      final rot = effectId.contains('spin') || effectId.contains('swirl') || effectId.contains('prism')
          ? wave * 12.0
          : wave * 2.5;
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        zoom: zoom,
        panX: wave * 0.04,
        panY: math.cos(tSec * freq * math.pi * 2.0) * mag * 0.03,
        rotationDeg: rot,
        blurSigma: effectId.contains('blur') ? mag * 8.0 : mag * 2.0,
        colorMatrix: effectId.contains('rgb') || effectId.contains('chromatic')
            ? buildColorMatrix(rScale: 1.0 + 0.25 * mag, bScale: 1.0 - 0.15 * mag)
            : _identityMatrix,
      );
    }

    if (effectId.contains('blur') || effectId == 'concat.pixelate' || effectId.contains('dissolve')) {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        blurSigma: (mag * 14.0).clamp(0.0, 24.0),
        zoom: effectId == 'concat.blur-frame' ? (0.85 + (1.0 - mag * 0.15)) : 1.0,
      );
    }

    if (effectId.contains('mirror')) {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        flipH: true,
        flipV: signed < -0.15,
      );
    }

    // Color / Film / Cinematic / Mood / Flash / Light filters
    if (effectId.contains('mono') || effectId == 'concat.silver' || effectId == 'concat.noir') {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        colorMatrix: buildColorMatrix(
          saturation: (1.0 - mag).clamp(0.0, 1.0),
          contrast: 1.0 + mag * 0.25,
        ),
      );
    }

    if (effectId.contains('warm') || effectId.contains('golden') || effectId.contains('autumn') || effectId.contains('sepia') || effectId.contains('vintage') || effectId.contains('film')) {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        colorMatrix: buildColorMatrix(
          brightness: signed * 0.08,
          contrast: 1.0 + mag * 0.15,
          saturation: 1.0 + signed * 0.2,
          rScale: 1.0 + mag * 0.16,
          bScale: (1.0 - mag * 0.12).clamp(0.6, 1.2),
        ),
        tintColor: const Color(0xFFFF9E44),
        tintAlpha: (mag * 0.12).clamp(0.0, 0.25),
      );
    }

    if (effectId.contains('cool') || effectId.contains('cyberpunk') || effectId.contains('night') || effectId.contains('aquamarine') || effectId.contains('winter')) {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        colorMatrix: buildColorMatrix(
          brightness: signed * 0.06,
          contrast: 1.0 + mag * 0.18,
          saturation: 1.0 + signed * 0.25,
          rScale: (1.0 - mag * 0.1).clamp(0.6, 1.2),
          bScale: 1.0 + mag * 0.2,
        ),
        tintColor: const Color(0xFF00E5FF),
        tintAlpha: (mag * 0.12).clamp(0.0, 0.25),
      );
    }

    if (effectId.contains('flash') || effectId.contains('fade-white') || effectId.contains('light-leak') || effectId.contains('bloom')) {
      final pulse = 0.5 + 0.5 * math.sin(tSec * 6.0);
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        tintColor: effectId.contains('light-leak') ? const Color(0xFFFF7043) : Colors.white,
        tintAlpha: (mag * (0.15 + 0.25 * pulse)).clamp(0.0, 0.45),
      );
    }

    if (effectId.contains('fade-black') || effectId.contains('vignette') || effectId.contains('moody')) {
      return ConcatPreviewState(
        effectId: effectId,
        kind: kind,
        intensityPct: intensityPct,
        tintColor: Colors.black,
        tintAlpha: (mag * 0.35).clamp(0.0, 0.55),
      );
    }

    return ConcatPreviewState(
      effectId: effectId,
      kind: kind,
      intensityPct: intensityPct,
      colorMatrix: buildColorMatrix(
        brightness: signed * 0.12,
        contrast: 1.0 + mag * 0.2,
        saturation: 1.0 + signed * 0.25,
      ),
    );
  }
}
