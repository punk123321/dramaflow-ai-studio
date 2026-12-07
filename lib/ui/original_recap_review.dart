import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/original_recap.dart';
import '../core/recap_to_recap.dart';
import '../state/original_recap_controller.dart';
import 'original_recap_widgets.dart';

/// Step 4: the scenes to edit, the output choices and, after the render, the finished files.
class OriginalReviewStep extends StatefulWidget {
  const OriginalReviewStep({super.key, required this.c});
  final OriginalRecapController c;

  @override
  State<OriginalReviewStep> createState() => _OriginalReviewStepState();
}

class _OriginalReviewStepState extends State<OriginalReviewStep> {
  // The scene cards keep their own text boxes; a stable number per card keeps them when the list is reordered.
  List<int> _uids = [];
  int _next = 1;
  int _tab = 0;

  OriginalRecapController get c => widget.c;

  void _syncUids() {
    final n = c.draft.scenes.length;
    while (_uids.length < n) {
      _uids.add(_next++);
    }
    if (_uids.length > n) _uids = _uids.sublist(0, n);
  }

  @override
  Widget build(BuildContext context) {
    _syncUids();
    final d = c.draft;
    final scenes = d.scenes;
    final warns = c.problems.where((w) => !w.contains('Scene မရှိ')).take(3).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrCard(
        title: 'Scenes (${scenes.length})',
        icon: Icons.view_list_rounded,
        trailing: TextButton.icon(
          key: const Key('or-add-scene'),
          onPressed: c.busy || scenes.length >= maxOriginalScenes ? null : c.addScene,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('ထည့်'),
        ),
        children: [
          if (scenes.isEmpty) const Text('Scene မရှိသေးပါ — Step 2 မှာ Script ရေးခိုင်းပါ (သို့) Gemini JSON ထည့်ပါ။', style: TextStyle(color: OrColors.dim, fontSize: 12)),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: scenes.length,
            onReorder: (a, b) {
              if (b > a) b -= 1;
              final u = [..._uids];
              u.insert(b, u.removeAt(a));
              _uids = u;
              c.moveScene(a, b);
            },
            itemBuilder: (_, i) => _SceneCard(
              key: ValueKey('or-scene-${_uids[i]}'),
              index: i,
              scene: scenes[i],
              enabled: !c.busy,
              onEdit: (edit) => c.editScene(i, edit),
              onDelete: () {
                if (i < _uids.length) _uids = [..._uids]..removeAt(i);
                c.deleteScene(i);
              },
            ),
          ),
          for (final w in warns) OrHint('⚠ $w'),
        ],
      ),
      const SizedBox(height: 14),
      OrCard(
        title: 'Output',
        icon: Icons.tune_rounded,
        children: [
          Row(children: [
            const Text('Aspect Ratio', style: TextStyle(color: OrColors.dim, fontSize: 13)),
            const Spacer(),
            SegmentedButton<bool>(
              key: const Key('or-aspect'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [ButtonSegment(value: false, label: Text('16:9')), ButtonSegment(value: true, label: Text('9:16'))],
              selected: {d.vertical},
              onSelectionChanged: c.busy ? null : (s) => c.update(d.copyWith(vertical: s.first)),
            ),
          ]),
          const SizedBox(height: 4),
          OrSwitch(
            key: const Key('or-shorts'),
            title: '1-Click Viral Shorts Auto-Cut (9:16)',
            sub: 'short_clip အမှတ်အသားပါတဲ့ scene တွေကို ၆၀ စက္ကန့်အတွင်း Short တစ်ခု လုပ်ပေးမယ်',
            value: d.autoShorts,
            onChanged: c.busy ? null : (v) => c.update(d.copyWith(autoShorts: v)),
          ),
          OrSwitch(
            key: const Key('or-thumbs'),
            title: 'Auto Thumbnail & Viral Titles',
            sub: 'ခေါင်းစဉ် ၃ ခုနဲ့ thumbnail စာ ၃ ခု၊ ပုံပါ ထုတ်ပေးမယ်',
            value: d.autoThumbs,
            onChanged: c.busy ? null : (v) => c.update(d.copyWith(autoThumbs: v)),
          ),
        ],
      ),
      if (c.result != null) ...[
        const SizedBox(height: 14),
        _ResultView(c: c, tab: _tab, onTab: (t) => setState(() => _tab = t)),
      ],
    ]);
  }
}

class _SceneCard extends StatefulWidget {
  const _SceneCard({super.key, required this.index, required this.scene, required this.enabled, required this.onEdit, required this.onDelete});
  final int index;
  final OriginalScene scene;
  final bool enabled;
  final void Function(OriginalScene Function(OriginalScene)) onEdit;
  final VoidCallback onDelete;

  @override
  State<_SceneCard> createState() => _SceneCardState();
}

class _SceneCardState extends State<_SceneCard> {
  late final _start = TextEditingController(text: formatRecapTime(widget.scene.sourceStart));
  late final _end = TextEditingController(text: formatRecapTime(widget.scene.sourceEnd));

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Widget _time(String key, String label, TextEditingController c, void Function(double) set) => Expanded(
        child: TextField(
          key: Key(key),
          controller: c,
          enabled: widget.enabled,
          style: const TextStyle(color: OrColors.text, fontSize: 13),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: const TextStyle(fontSize: 11, color: OrColors.dim),
            isDense: true,
            filled: true,
            fillColor: OrColors.card,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: OrColors.border)),
          ),
          onChanged: (v) {
            final t = parseRecapTimestamp(v, -1);
            if (t >= 0) set(t);
          },
        ),
      );

  Widget _drop<T>(String key, T value, Map<T, String> items, void Function(T) onPick) => DropdownButton<T>(
        key: Key(key),
        value: value,
        isDense: true,
        dropdownColor: OrColors.card,
        underline: const SizedBox.shrink(),
        style: const TextStyle(color: OrColors.text, fontSize: 12),
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: widget.enabled ? (v) => v == null ? null : onPick(v) : null,
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.scene;
    final i = widget.index;
    final side = s.speaker == 'sidekick';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      decoration: BoxDecoration(color: OrColors.field, borderRadius: BorderRadius.circular(14), border: Border.all(color: s.isHook ? OrColors.accent : OrColors.border)),
      child: Material(type: MaterialType.transparency, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_indicator_rounded, color: OrColors.dim))),
          Text('Scene ${i + 1}${s.isHook ? ' · HOOK' : ''}', style: const TextStyle(color: OrColors.text, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          ActionChip(
            key: Key('or-speaker-$i'),
            visualDensity: VisualDensity.compact,
            backgroundColor: side ? OrColors.purple : OrColors.accent,
            label: Text(side ? 'sidekick' : 'main', style: const TextStyle(fontSize: 11, color: Colors.white)),
            onPressed: widget.enabled ? () => widget.onEdit((x) => x.copyWith(speaker: x.speaker == 'sidekick' ? 'main' : 'sidekick')) : null,
          ),
          const Spacer(),
          Text('${s.length.toStringAsFixed(1)}s', style: const TextStyle(color: OrColors.faint, fontSize: 12)),
          IconButton(key: Key('or-del-$i'), tooltip: 'ဖျက်', icon: const Icon(Icons.delete_outline_rounded, size: 20, color: OrColors.dim), onPressed: widget.enabled ? widget.onDelete : null),
        ]),
        OrText(
          key: Key('or-text-$i'),
          value: s.text,
          minLines: 2,
          maxLines: 6,
          fontSize: 13,
          enabled: widget.enabled,
          hint: 'Commentator စာသား',
          onChanged: (v) => widget.onEdit((x) => x.copyWith(text: v)),
        ),
        const SizedBox(height: 8),
        Row(children: [
          _time('or-start-$i', 'စ (m:ss)', _start, (t) => widget.onEdit((x) => x.copyWith(sourceStart: t))),
          const SizedBox(width: 8),
          _time('or-end-$i', 'ဆုံး (m:ss)', _end, (t) => widget.onEdit((x) => x.copyWith(sourceEnd: t))),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 14, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _drop<String>('or-mood-$i', s.mood, originalMoods, (v) => widget.onEdit((x) => x.copyWith(mood: v))),
          _drop<String>('or-sfx-$i', s.sfx ?? '', {'': 'SFX မရှိ', ...originalSfx}, (v) => widget.onEdit((x) => x.copyWith(sfx: v.isEmpty ? null : v))),
          _drop<String>('or-motion-$i', s.motion, recapMotions, (v) => widget.onEdit((x) => x.copyWith(motion: v))),
        ]),
        SwitchListTile(
          key: Key('or-short-$i'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('short_clip (Viral Short ထဲ ထည့်)', style: TextStyle(color: OrColors.text, fontSize: 12)),
          value: s.shortClip,
          onChanged: widget.enabled ? (v) => widget.onEdit((x) => x.copyWith(shortClip: v)) : null,
        ),
      ])),
    );
  }
}

/// A finished video with a small player; if the phone cannot play it here, the file is still there to save.
class _VideoPreview extends StatefulWidget {
  const _VideoPreview({super.key, required this.path});
  final String path;
  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _p;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final p = VideoPlayerController.file(File(widget.path));
      await p.initialize();
      await p.setLooping(true);
      if (!mounted) {
        await p.dispose();
        return;
      }
      setState(() => _p = p);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _p?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null || !p.value.isInitialized) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
        child: Text(_failed ? 'Preview မပြနိုင်ပါ — ဖိုင်ကို သိမ်းလို့ ရပါတယ်' : 'ဖွင့်နေတယ်…', style: const TextStyle(color: OrColors.faint, fontSize: 12)),
      );
    }
    return Column(children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: AspectRatio(aspectRatio: p.value.aspectRatio, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: VideoPlayer(p))),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => setState(() => p.value.isPlaying ? p.pause() : p.play()),
          icon: Icon(p.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
          label: Text(p.value.isPlaying ? 'ရပ်' : 'ကြည့်'),
        ),
      ),
    ]);
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.c, required this.tab, required this.onTab});
  final OriginalRecapController c;
  final int tab;
  final ValueChanged<int> onTab;

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

  Future<void> _save(BuildContext context, String path) async {
    final ok = await c.saveVideo(path);
    if (ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('သိမ်းပြီးပါပြီ')));
  }

  @override
  Widget build(BuildContext context) {
    final r = c.result!;
    Widget body;
    if (tab == 0) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _VideoPreview(key: ValueKey(r.masterPath), path: r.masterPath),
        OrHint('${r.masterPath.split('/').last} · ${_mb(r.masterBytes)}'),
        const SizedBox(height: 8),
        FilledButton.icon(key: const Key('or-save-master'), onPressed: () => _save(context, r.masterPath), icon: const Icon(Icons.save_alt_rounded), label: const Text('Gallery / သိမ်း')),
      ]);
    } else if (tab == 1) {
      final sp = r.shortsPath;
      body = sp == null
          ? const OrHint('Short မထုတ်ထားပါ — Step 4 မှာ Viral Shorts ကို ဖွင့်ပြီး scene တချို့မှာ short_clip ကို ဖွင့်ထားပါ။')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _VideoPreview(key: ValueKey(sp), path: sp),
              OrHint('${sp.split('/').last} · ${_mb(r.shortsBytes)}'),
              const SizedBox(height: 8),
              FilledButton.icon(key: const Key('or-save-short'), onPressed: () => _save(context, sp), icon: const Icon(Icons.save_alt_rounded), label: const Text('Gallery / သိမ်း')),
            ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (r.thumbnails.isNotEmpty)
          SizedBox(
            height: 130,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final t in r.thumbnails)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(t.path), height: 130, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 200, color: Colors.black, alignment: Alignment.center, child: Text(t.text, style: const TextStyle(color: OrColors.dim, fontSize: 12)))),
                  ),
                ),
            ]),
          ),
        if (r.thumbnails.isNotEmpty) const SizedBox(height: 10),
        const Text('Viral Titles', style: TextStyle(color: OrColors.text, fontWeight: FontWeight.w600, fontSize: 13)),
        if (r.viralTitles.isEmpty) const OrHint('ခေါင်းစဉ် မရှိပါ'),
        for (var i = 0; i < r.viralTitles.length; i++) _CopyRow(key: Key('or-title-$i'), text: r.viralTitles[i]),
        const SizedBox(height: 10),
        const Text('Thumbnail စာ', style: TextStyle(color: OrColors.text, fontWeight: FontWeight.w600, fontSize: 13)),
        if (r.thumbnailTexts.isEmpty) const OrHint('Thumbnail စာ မရှိပါ'),
        for (var i = 0; i < r.thumbnailTexts.length; i++) _CopyRow(key: Key('or-thumbtext-$i'), text: r.thumbnailTexts[i]),
      ]);
    }
    return OrCard(
      title: 'Result',
      icon: Icons.check_circle_outline_rounded,
      children: [
        SegmentedButton<int>(
          key: const Key('or-result-tabs'),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(value: 0, label: Text('Master MP4')),
            ButtonSegment(value: 1, label: Text('Shorts 9:16')),
            ButtonSegment(value: 2, label: Text('Titles')),
          ],
          selected: {tab},
          onSelectionChanged: (s) => onTab(s.first),
        ),
        const SizedBox(height: 12),
        body,
        for (final n in r.notes) OrHint('ℹ $n'),
      ],
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Expanded(child: SelectableText(text, style: const TextStyle(color: OrColors.text, fontSize: 13))),
          IconButton(
            tooltip: 'ကူး',
            icon: const Icon(Icons.copy_rounded, size: 18, color: OrColors.dim),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ကူးပြီးပါပြီ')));
            },
          ),
        ]),
      );
}
