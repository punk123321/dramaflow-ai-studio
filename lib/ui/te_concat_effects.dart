import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/transformative_plan.dart';

/// A single effect/filter/transition/audio item ported from Concat's
/// `concat-effects/packages` catalogue (154 built-in items).
@immutable
class ConcatEffectItem {
  const ConcatEffectItem({
    required this.id,
    required this.name,
    required this.category,
    required this.kind,
  });

  final String id;
  final String name;
  final String category;
  final String kind; // 'effect' | 'filter' | 'transition' | 'audio'
}

/// Full Concat catalogue (154 items) organized cleanly for DramaFlow's editor.
abstract final class ConcatEffectsCatalogue {
  static const List<ConcatEffectItem> effects = [
    ConcatEffectItem(id: 'concat.beat-pulse', name: 'Beat Pulse', category: 'Flash', kind: 'effect'),
    ConcatEffectItem(id: 'concat.beat-shake', name: 'Beat Shake', category: 'Shake', kind: 'effect'),
    ConcatEffectItem(id: 'concat.bloom-pulse', name: 'Bloom Pulse', category: 'Light', kind: 'effect'),
    ConcatEffectItem(id: 'concat.blur-frame', name: 'Blur Frame', category: 'Blur', kind: 'effect'),
    ConcatEffectItem(id: 'concat.chroma-key', name: 'Chroma Key', category: 'Cutout', kind: 'effect'),
    ConcatEffectItem(id: 'concat.chromatic-aberration', name: 'Chromatic Aberration', category: 'Distort', kind: 'effect'),
    ConcatEffectItem(id: 'concat.color-wheels', name: 'Color Wheels', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.contrast', name: 'Contrast', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.corona', name: 'Corona', category: 'Film', kind: 'effect'),
    ConcatEffectItem(id: 'concat.curves', name: 'Curves', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.duotone', name: 'Duotone', category: 'Stylize', kind: 'effect'),
    ConcatEffectItem(id: 'concat.exposure', name: 'Exposure', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.film-grain', name: 'Film Grain', category: 'Stylize', kind: 'effect'),
    ConcatEffectItem(id: 'concat.fisheye', name: 'Fisheye', category: 'Distort', kind: 'effect'),
    ConcatEffectItem(id: 'concat.flash', name: 'Flash', category: 'Flash', kind: 'effect'),
    ConcatEffectItem(id: 'concat.flicker', name: 'Flicker', category: 'Flash', kind: 'effect'),
    ConcatEffectItem(id: 'concat.gaussian-blur', name: 'Gaussian Blur', category: 'Blur', kind: 'effect'),
    ConcatEffectItem(id: 'concat.glitch', name: 'Glitch', category: 'Glitch', kind: 'effect'),
    ConcatEffectItem(id: 'concat.glow', name: 'Glow', category: 'Stylize', kind: 'effect'),
    ConcatEffectItem(id: 'concat.halation', name: 'Halation', category: 'Film', kind: 'effect'),
    ConcatEffectItem(id: 'concat.halftone', name: 'Halftone', category: 'Retro', kind: 'effect'),
    ConcatEffectItem(id: 'concat.impact', name: 'Impact', category: 'Shake', kind: 'effect'),
    ConcatEffectItem(id: 'concat.kaleidoscope', name: 'Kaleidoscope', category: 'Split & Mirror', kind: 'effect'),
    ConcatEffectItem(id: 'concat.lens-flare', name: 'Lens Flare', category: 'Light', kind: 'effect'),
    ConcatEffectItem(id: 'concat.light-leak', name: 'Light Leak', category: 'Light', kind: 'effect'),
    ConcatEffectItem(id: 'concat.luma-key', name: 'Luma Key', category: 'Cutout', kind: 'effect'),
    ConcatEffectItem(id: 'concat.mirror', name: 'Mirror', category: 'Split & Mirror', kind: 'effect'),
    ConcatEffectItem(id: 'concat.motion-blur', name: 'Motion Blur', category: 'Blur', kind: 'effect'),
    ConcatEffectItem(id: 'concat.old-film', name: 'Old Film', category: 'Film', kind: 'effect'),
    ConcatEffectItem(id: 'concat.pixelate', name: 'Pixelate', category: 'Distort', kind: 'effect'),
    ConcatEffectItem(id: 'concat.posterize', name: 'Posterize', category: 'Stylize', kind: 'effect'),
    ConcatEffectItem(id: 'concat.prism-shake', name: 'Prism Shake', category: 'Shake', kind: 'effect'),
    ConcatEffectItem(id: 'concat.remove-black', name: 'Remove Black', category: 'Cutout', kind: 'effect'),
    ConcatEffectItem(id: 'concat.rgb-flash', name: 'RGB Flash', category: 'Flash', kind: 'effect'),
    ConcatEffectItem(id: 'concat.saturation', name: 'Saturation', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.shake', name: 'Shake', category: 'Shake', kind: 'effect'),
    ConcatEffectItem(id: 'concat.sharpen', name: 'Sharpen', category: 'Basic', kind: 'effect'),
    ConcatEffectItem(id: 'concat.split-screen', name: 'Split Screen', category: 'Split & Mirror', kind: 'effect'),
    ConcatEffectItem(id: 'concat.strobe', name: 'Strobe', category: 'Flash', kind: 'effect'),
    ConcatEffectItem(id: 'concat.vhs-tracking', name: 'VHS Tracking', category: 'Retro', kind: 'effect'),
    ConcatEffectItem(id: 'concat.vignette', name: 'Vignette', category: 'Stylize', kind: 'effect'),
    ConcatEffectItem(id: 'concat.white-balance', name: 'White Balance', category: 'Color', kind: 'effect'),
    ConcatEffectItem(id: 'concat.zoom-blur', name: 'Zoom Blur', category: 'Blur', kind: 'effect'),
    ConcatEffectItem(id: 'concat.zoom-pulse', name: 'Zoom Pulse', category: 'Shake', kind: 'effect')
  ];

  static const List<ConcatEffectItem> transitions = [
    ConcatEffectItem(id: 'concat.blinds', name: 'Blinds', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.blur-dissolve', name: 'Blur Dissolve', category: 'Dissolve', kind: 'transition'),
    ConcatEffectItem(id: 'concat.clock-wipe', name: 'Clock Wipe', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.cube', name: 'Cube', category: 'Spin', kind: 'transition'),
    ConcatEffectItem(id: 'concat.dissolve', name: 'Dissolve', category: 'Basic', kind: 'transition'),
    ConcatEffectItem(id: 'concat.doors', name: 'Doors', category: 'Slide', kind: 'transition'),
    ConcatEffectItem(id: 'concat.fade-black', name: 'Fade to Black', category: 'Basic', kind: 'transition'),
    ConcatEffectItem(id: 'concat.fade-white', name: 'Fade to White', category: 'Basic', kind: 'transition'),
    ConcatEffectItem(id: 'concat.film-burn', name: 'Film Burn', category: 'Dissolve', kind: 'transition'),
    ConcatEffectItem(id: 'concat.flash-transition', name: 'Flash', category: 'Light', kind: 'transition'),
    ConcatEffectItem(id: 'concat.glitch-transition', name: 'Glitch', category: 'Glitch', kind: 'transition'),
    ConcatEffectItem(id: 'concat.glitch-warp', name: 'Glitch Warp', category: 'Glitch', kind: 'transition'),
    ConcatEffectItem(id: 'concat.iris', name: 'Iris', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.light-leak-flash', name: 'Light Leak Flash', category: 'Light', kind: 'transition'),
    ConcatEffectItem(id: 'concat.light-leak-transition', name: 'Light Leak', category: 'Light', kind: 'transition'),
    ConcatEffectItem(id: 'concat.linear-wipe', name: 'Linear Wipe', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.luma-wipe', name: 'Luma Wipe', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.mosaic', name: 'Mosaic', category: 'Dissolve', kind: 'transition'),
    ConcatEffectItem(id: 'concat.push', name: 'Push', category: 'Slide', kind: 'transition'),
    ConcatEffectItem(id: 'concat.rgb-split-wipe', name: 'RGB Split', category: 'Glitch', kind: 'transition'),
    ConcatEffectItem(id: 'concat.ripple', name: 'Ripple', category: 'Distort', kind: 'transition'),
    ConcatEffectItem(id: 'concat.shape-wipe', name: 'Shape Wipe', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.slide', name: 'Slide', category: 'Slide', kind: 'transition'),
    ConcatEffectItem(id: 'concat.spin', name: 'Spin', category: 'Spin', kind: 'transition'),
    ConcatEffectItem(id: 'concat.swirl', name: 'Swirl', category: 'Spin', kind: 'transition'),
    ConcatEffectItem(id: 'concat.whip-pan', name: 'Whip Pan', category: 'Wipe', kind: 'transition'),
    ConcatEffectItem(id: 'concat.zoom-blur-transition', name: 'Zoom Blur', category: 'Zoom', kind: 'transition'),
    ConcatEffectItem(id: 'concat.zoom-transition', name: 'Zoom', category: 'Zoom', kind: 'transition')
  ];

  static const List<ConcatEffectItem> filters = [
    ConcatEffectItem(id: 'concat.adjust', name: 'Adjust', category: 'Adjust', kind: 'filter'),
    ConcatEffectItem(id: 'concat.after-hours', name: 'After Hours', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.aquamarine', name: 'Aquamarine', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.autumn', name: 'Autumn', category: 'Scenery', kind: 'filter'),
    ConcatEffectItem(id: 'concat.bleach-bypass', name: 'Bleach Bypass', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.blush', name: 'Blush', category: 'Portrait', kind: 'filter'),
    ConcatEffectItem(id: 'concat.bronze', name: 'Bronze', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.city-lights', name: 'City Lights', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.classic-chrome', name: 'Classic Chrome', category: 'Film', kind: 'filter'),
    ConcatEffectItem(id: 'concat.clean', name: 'Clean', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.cloudless-sky', name: 'Cloudless Sky', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.contrast-pop', name: 'Contrast Pop', category: 'Color', kind: 'filter'),
    ConcatEffectItem(id: 'concat.cool', name: 'Cool', category: 'Color', kind: 'filter'),
    ConcatEffectItem(id: 'concat.cool-blue', name: 'Cool Blue', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.cyberpunk', name: 'Cyberpunk', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.delicious', name: 'Delicious', category: 'Food', kind: 'filter'),
    ConcatEffectItem(id: 'concat.dreamy', name: 'Dreamy', category: 'Vibe', kind: 'filter'),
    ConcatEffectItem(id: 'concat.falling-dust', name: 'Falling Dust', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.film', name: 'Film', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.fresh', name: 'Fresh', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.golden-hour', name: 'Golden Hour', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.high-contrast-mono', name: 'High-Contrast Mono', category: 'Black & White', kind: 'filter'),
    ConcatEffectItem(id: 'concat.indie', name: 'Indie', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.instant-print', name: 'Instant Print', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.landscape-pop', name: 'Vivid Landscape', category: 'Scenery', kind: 'filter'),
    ConcatEffectItem(id: 'concat.linen', name: 'Linen', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.luminous', name: 'Luminous', category: 'Portrait', kind: 'filter'),
    ConcatEffectItem(id: 'concat.mint-haze', name: 'Mint Haze', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.mono', name: 'Mono', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.moody', name: 'Moody', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.natural', name: 'Natural', category: 'Portrait', kind: 'filter'),
    ConcatEffectItem(id: 'concat.neon', name: 'Neon', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.night', name: 'Night', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.noir', name: 'Noir', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.pink-fuzz', name: 'Pink Fuzz', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.point-and-shoot', name: 'Point and Shoot', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.retro-70s', name: 'Retro 70s', category: 'Film', kind: 'filter'),
    ConcatEffectItem(id: 'concat.retro-cartoon', name: 'Retro Cartoon', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.rosy', name: 'Rosy', category: 'Portrait', kind: 'filter'),
    ConcatEffectItem(id: 'concat.sci-fi', name: 'Sci-Fi', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.silver', name: 'Silver', category: 'Black & White', kind: 'filter'),
    ConcatEffectItem(id: 'concat.soft-light', name: 'Soft Light', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.spooky', name: 'Spooky', category: 'Stylised', kind: 'filter'),
    ConcatEffectItem(id: 'concat.super-8', name: 'Super 8', category: 'Film', kind: 'filter'),
    ConcatEffectItem(id: 'concat.teal-orange', name: 'Teal & Orange', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.tropical', name: 'Tropical', category: 'Scenery', kind: 'filter'),
    ConcatEffectItem(id: 'concat.vaporwave', name: 'Vaporwave', category: 'Vibe', kind: 'filter'),
    ConcatEffectItem(id: 'concat.vhs', name: 'VHS', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.vibrance', name: 'Vibrance', category: 'Color', kind: 'filter'),
    ConcatEffectItem(id: 'concat.vintage', name: 'Vintage', category: 'Retro', kind: 'filter'),
    ConcatEffectItem(id: 'concat.vivid', name: 'Vivid', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.walnut', name: 'Walnut', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.warm', name: 'Warm', category: 'Color', kind: 'filter'),
    ConcatEffectItem(id: 'concat.wet-street', name: 'Wet Street', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.whitewash', name: 'Whitewash', category: 'Everyday', kind: 'filter'),
    ConcatEffectItem(id: 'concat.window-seat', name: 'Window Seat', category: 'Cinematic', kind: 'filter'),
    ConcatEffectItem(id: 'concat.winter-cool', name: 'Winter Cool', category: 'Scenery', kind: 'filter')
  ];

  static const List<ConcatEffectItem> audio = [
    ConcatEffectItem(id: 'concat.bass', name: 'Bass', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.bright', name: 'Bright', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.cathedral', name: 'Cathedral', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.chipmunk', name: 'Chipmunk', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.deep', name: 'Deep', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.denoise', name: 'Noise Reduction', category: 'Clean', kind: 'audio'),
    ConcatEffectItem(id: 'concat.distorted', name: 'Distorted', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.echo', name: 'Echo', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.enhance-voice', name: 'Enhance Voice', category: 'Clean', kind: 'audio'),
    ConcatEffectItem(id: 'concat.hall', name: 'Hall', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.lofi', name: 'Lo-fi', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.loudness', name: 'Normalize Loudness', category: 'Clean', kind: 'audio'),
    ConcatEffectItem(id: 'concat.megaphone', name: 'Megaphone', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.pitch', name: 'Pitch', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.plate', name: 'Plate', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.radio', name: 'Radio', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.robot', name: 'Robot', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.room', name: 'Room', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.stadium', name: 'Stadium', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.sweet', name: 'Sweet', category: 'Voice', kind: 'audio'),
    ConcatEffectItem(id: 'concat.telephone', name: 'Telephone', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.treble', name: 'Treble', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.underwater', name: 'Underwater', category: 'Space', kind: 'audio'),
    ConcatEffectItem(id: 'concat.vinyl', name: 'Vinyl', category: 'Tone', kind: 'audio'),
    ConcatEffectItem(id: 'concat.whisper', name: 'Whisper', category: 'Voice', kind: 'audio')
  ];

  static List<ConcatEffectItem> byTab(String tab) => switch (tab) {
        'Effects' => effects,
        'Transitions' => transitions,
        'Filters' => filters,
        'Audio FX' => audio,
        _ => [...effects, ...filters, ...transitions, ...audio],
      };
}

/// Concat-style Effects & Filters Drawer with Category Tabs,
/// Lime-Green Check Badges, and Center-Zero (-100%..0..+100%) Intensity Slider.
class TeConcatEffectsBar extends StatefulWidget {
  const TeConcatEffectsBar({
    super.key,
    required this.selectedOp,
    required this.onApplyPreset,
    required this.onIntensityChanged,
  });

  final TransformOp? selectedOp;
  final void Function(String presetId, Map<String, Object?> patch) onApplyPreset;
  final void Function(TransformOp op, double intensityPct, bool save) onIntensityChanged;

  @override
  State<TeConcatEffectsBar> createState() => _TeConcatEffectsBarState();
}

class _TeConcatEffectsBarState extends State<TeConcatEffectsBar> {
  static const _tabs = ['All', 'Effects', 'Transitions', 'Filters', 'Audio FX'];
  String _selectedTab = 'All';
  String _activeId = 'concat.beat-pulse';
  String _activeName = 'Beat Pulse';
  double _intensityPct = 50.0; // -100..100, 0 at center

  Map<String, Object?> _buildPatch(String id, String kind, double pct) {
    final mag = (pct.abs() / 100.0).clamp(0.0, 1.0);
    final signed = pct / 100.0;
    if (kind == 'audio') {
      return {
        'audioFxId': id,
        'intensity': pct.round(),
        'gain': double.parse((1.0 + signed * 0.8).toStringAsFixed(2)),
      };
    }
    if (kind == 'transition') {
      return {
        'transitionId': id,
        'intensity': pct.round(),
        'durationSec': double.parse((0.25 + mag * 1.25).toStringAsFixed(2)),
      };
    }
    return {
      'effectId': id,
      'effectKind': kind,
      'intensity': pct.round(),
      'strength': double.parse((mag * 35.0).toStringAsFixed(1)),
      'size': double.parse((0.04 + mag * 0.18).toStringAsFixed(3)),
    };
  }

  void _pickItem(ConcatEffectItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      _activeId = item.id;
      _activeName = item.name;
    });
    widget.onApplyPreset(item.id, _buildPatch(item.id, item.kind, _intensityPct));
  }

  @override
  Widget build(BuildContext context) {
    const lime = Color(0xFFA3E635);
    final items = ConcatEffectsCatalogue.byTab(_selectedTab);
    final op = widget.selectedOp;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111315),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_fix_high_rounded, size: 16, color: lime),
              const SizedBox(width: 6),
              Text(
                'Effects (${items.length})',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                _activeName,
                style: const TextStyle(color: lime, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final t = _tabs[idx];
                final active = _selectedTab == t;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedTab = t);
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: active ? lime.withValues(alpha: 0.2) : Colors.white10,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: active ? lime : Colors.white12),
                    ),
                    child: Text(
                      t,
                      style: TextStyle(
                        color: active ? lime : Colors.white70,
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = items[idx];
                final active = _activeId == item.id;
                final cardTint = switch (item.kind) {
                  'transition' => const Color(0xFF0E7490),
                  'filter' => const Color(0xFF6D28D9),
                  'audio' => const Color(0xFF047857),
                  _ => const Color(0xFF9D174D),
                };
                return GestureDetector(
                  onTap: () => _pickItem(item),
                  child: SizedBox(
                    width: 66,
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: cardTint.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active ? lime : Colors.white12,
                              width: active ? 2 : 1,
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                item.name.characters.take(2).toString().toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (active)
                                Positioned(
                                  bottom: 2,
                                  right: 2,
                                  child: Container(
                                    width: 15,
                                    height: 15,
                                    decoration: const BoxDecoration(color: lime, shape: BoxShape.circle),
                                    child: const Icon(Icons.check, size: 10, color: Colors.black),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: active ? Colors.white : DfColors.muted,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                _activeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '${_intensityPct.round()}%',
                style: const TextStyle(color: lime, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          _CenterZeroSlider(
            value: _intensityPct,
            min: -100,
            max: 100,
            activeColor: lime,
            onChanged: (v) {
              setState(() => _intensityPct = v);
              if (op != null) widget.onIntensityChanged(op, v, false);
            },
            onChangeEnd: (v) {
              if (op != null) widget.onIntensityChanged(op, v, true);
            },
          ),
        ],
      ),
    );
  }
}

class _CenterZeroSlider extends StatelessWidget {
  const _CenterZeroSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.activeColor,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final Color activeColor;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  void _updateFromDx(double dx, double width) {
    if (width <= 0) return;
    final frac = (dx / width).clamp(0.0, 1.0);
    final v = min + frac * (max - min);
    final snapped = v.abs() < 3.0 ? 0.0 : double.parse(v.toStringAsFixed(0));
    onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: LayoutBuilder(builder: (context, bc) {
        final w = bc.maxWidth;
        final span = (max - min) == 0 ? 1.0 : (max - min);
        final zeroFrac = ((0.0 - min) / span).clamp(0.0, 1.0);
        final valFrac = ((value - min) / span).clamp(0.0, 1.0);
        final zeroX = zeroFrac * w;
        final valX = valFrac * w;
        final fillLeft = zeroX < valX ? zeroX : valX;
        final fillWidth = (valX - zeroX).abs();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromDx(d.localPosition.dx, w),
          onHorizontalDragUpdate: (d) => _updateFromDx(d.localPosition.dx, w),
          onHorizontalDragEnd: (_) => onChangeEnd(value),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 6,
                width: w,
                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
              ),
              Positioned(
                left: fillLeft,
                child: Container(
                  height: 6,
                  width: fillWidth,
                  decoration: BoxDecoration(color: activeColor, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              Positioned(
                left: zeroX - 1.5,
                child: Container(width: 3, height: 14, color: Colors.white70),
              ),
              Positioned(
                left: (valX - 8).clamp(0.0, w - 16.0),
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: activeColor, width: 2),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
