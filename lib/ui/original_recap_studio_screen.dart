import 'dart:io';

import 'package:flutter/material.dart';

import '../core/original_recap.dart';
import '../core/recap_to_recap.dart' show recapLanguages;
import '../state/original_recap_controller.dart';
import 'nara_voice_card.dart';
import 'original_recap_review.dart';
import 'original_recap_widgets.dart';

/// Original-to-Recap Studio: a long video (or its subtitles) -> a story script in the person's chosen voice ->
/// voices and mood -> editable scenes -> the finished MP4, a vertical short and thumbnails. Four calm steps, dark.
/// Online = the person's own Colab server; Offline = everything on the phone with a Gemini chat copy-paste in the middle.
class OriginalRecapStudioScreen extends StatefulWidget {
  const OriginalRecapStudioScreen({super.key, this.controller});

  /// Replaceable in tests.
  final OriginalRecapController? controller;

  @override
  State<OriginalRecapStudioScreen> createState() => _OriginalRecapStudioScreenState();
}

class _OriginalRecapStudioScreenState extends State<OriginalRecapStudioScreen> with WidgetsBindingObserver {
  late final OriginalRecapController c = widget.controller ?? OriginalRecapController();
  late final bool _owns = widget.controller == null;

  static const _steps = ['Source', 'Story', 'Voice', 'Export'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.flush();
    if (_owns) c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the Gemini app: if the answer is on the clipboard, offer it (never applied by itself).
    if (state == AppLifecycleState.resumed) c.checkClipboard();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: OrColors.bg,
        colorScheme: Theme.of(context).colorScheme.copyWith(brightness: Brightness.dark, primary: OrColors.accent, secondary: OrColors.purple),
      ),
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Scaffold(
          backgroundColor: OrColors.bg,
          appBar: AppBar(
            backgroundColor: OrColors.bg,
            elevation: 0,
            foregroundColor: Colors.white,
            titleSpacing: 0,
            title: const Text('Original Recap Studio', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SegmentedButton<OriginalMode>(
                  key: const Key('or-mode'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: OriginalMode.online, label: Text('Online')),
                    ButtonSegment(value: OriginalMode.offline, label: Text('Offline')),
                  ],
                  selected: {c.draft.mode},
                  onSelectionChanged: c.busy ? null : (s) => c.update(c.draft.copyWith(mode: s.first)),
                ),
              ),
            ],
          ),
          body: !c.loaded
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  _StepBar(step: c.draft.step, onTap: c.busy ? null : c.setStep),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        if (c.clipboardOffer != null) _OfferBanner(c: c),
                        if (c.draft.step == 0) _Step1(c: c),
                        if (c.draft.step == 1) _Step2(c: c),
                        if (c.draft.step == 2) _Step3(c: c),
                        if (c.draft.step == 3) OriginalReviewStep(c: c),
                        _Messages(c: c),
                      ],
                    ),
                  ),
                  _BottomBar(c: c),
                ]),
        ),
      ),
    );
  }
}

class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.onTap});
  final int step;
  final void Function(int)? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: InkWell(
                key: Key('or-step-$i'),
                borderRadius: BorderRadius.circular(10),
                onTap: onTap == null ? null : () => onTap!(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(color: i <= step ? OrColors.accent : OrColors.border, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: 6),
                    Text('${i + 1} · ${_OriginalRecapStudioScreenState._steps[i]}', style: TextStyle(color: i == step ? OrColors.text : OrColors.faint, fontSize: 11, fontWeight: i == step ? FontWeight.bold : FontWeight.normal)),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) {
    final step = c.draft.step;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(color: OrColors.card, border: Border(top: BorderSide(color: OrColors.border))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (c.busy) ...[
            LinearProgressIndicator(value: c.progress > 0 ? c.progress.clamp(0.0, 1.0).toDouble() : null, color: OrColors.accent, backgroundColor: OrColors.border),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text('${(c.progress * 100).round()}% · ${c.status}', style: const TextStyle(color: OrColors.dim, fontSize: 12))),
              TextButton(key: const Key('or-cancel'), onPressed: c.cancel, child: const Text('ရပ်')),
            ]),
          ],
          Row(children: [
            if (step > 0) ...[
              OutlinedButton(key: const Key('or-back'), onPressed: c.busy ? null : () => c.setStep(step - 1), child: const Text('Back')),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: step < 3
                  ? FilledButton(key: const Key('or-next'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: c.busy ? null : () => c.setStep(step + 1), child: const Text('Next'))
                  : FilledButton.icon(
                      key: const Key('or-render'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: c.busy || c.draft.scenes.isEmpty ? null : c.render,
                      icon: const Icon(Icons.rocket_launch_rounded),
                      label: Text(c.online ? 'Render MP4 (server မှာ)' : 'Render MP4 (ဖုန်းထဲမှာ)'),
                    ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (c.error != null) Text(c.error!, key: const Key('or-error'), style: TextStyle(color: Colors.red.shade300, fontSize: 13, height: 1.4)),
          if (c.needsNaraDownload && c.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: NaraVoiceCard(key: const Key('or-nara-prompt'), enabled: !c.busy, pickers: _naraPickers(c)),
            ),
          if (c.info != null && c.error == null) Text(c.info!, key: const Key('or-info'), style: const TextStyle(color: Colors.greenAccent, fontSize: 13, height: 1.4)),
          if (c.pendingMemory != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OrCard(title: 'Series Memory အသစ်', icon: Icons.menu_book_outlined, children: [
                Text('${c.pendingMemory!.seriesName.isEmpty ? '(အမည်မရှိ)' : c.pendingMemory!.seriesName} · EP ${c.pendingMemory!.episodeNumber} — နာမည်ပြောင် ${c.pendingMemory!.characterNicknames.length} ခု', style: const TextStyle(color: OrColors.dim, fontSize: 12)),
                const SizedBox(height: 8),
                Row(children: [
                  FilledButton(key: const Key('or-memory-apply'), onPressed: c.applyPendingMemory, child: const Text('သိမ်းမယ်')),
                  const SizedBox(width: 8),
                  TextButton(onPressed: c.dismissPendingMemory, child: const Text('မလို')),
                ]),
              ]),
            ),
        ]),
      );
}

class _OfferBanner extends StatelessWidget {
  const _OfferBanner({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OrCard(title: 'Clipboard ထဲမှာ Script တွေ့တယ်', icon: Icons.content_paste_go_rounded, children: [
          const Text('Gemini က ပြန်ပေးတဲ့ JSON ကို ကူးထားတာ တွေ့တယ် — ထည့်မလား?', style: TextStyle(color: OrColors.dim, fontSize: 12)),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton(key: const Key('or-offer-accept'), onPressed: c.acceptClipboardOffer, child: const Text('ထည့်မယ်')),
            const SizedBox(width: 8),
            TextButton(onPressed: c.dismissClipboardOffer, child: const Text('မလို')),
          ]),
        ]),
      );
}

// ------------------------------------------------------------------ step 1

class _Step1 extends StatelessWidget {
  const _Step1({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) {
    final d = c.draft;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (c.online) _online(context, d) else _offline(d),
      const SizedBox(height: 14),
      _SeriesCard(c: c),
    ]);
  }

  Widget _online(BuildContext context, OriginalDraft d) => OrCard(
        title: 'Online (Colab server)',
        icon: Icons.cloud_outlined,
        trailing: c.checking
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : Chip(
                key: const Key('or-health'),
                visualDensity: VisualDensity.compact,
                label: Text(c.backendOnline ? 'online' : 'မချိတ်ရသေး', style: const TextStyle(fontSize: 11)),
                backgroundColor: c.backendOnline ? Colors.green.shade900 : OrColors.border,
              ),
        children: [
          OrText(
            key: const Key('or-backend'),
            value: d.backendUrl,
            hint: 'Backend URL (https://xxxx.trycloudflare.com)',
            keyboard: TextInputType.url,
            onChanged: (v) => c.update(d.copyWith(backendUrl: v)),
            suffix: IconButton(key: const Key('or-health-check'), icon: const Icon(Icons.wifi_tethering_rounded, size: 20), tooltip: 'စစ်ကြည့်', onPressed: c.busy ? null : c.checkBackend),
          ),
          const SizedBox(height: 12),
          OrText(key: const Key('or-url'), value: d.url, hint: 'YouTube link', keyboard: TextInputType.url, onChanged: (v) => c.update(d.copyWith(url: v))),
          const OrHint('Server က ဒီ link ကို ကိုယ်တိုင် ဒေါင်းတယ် — ဖုန်းထဲက MP4 ကို Online မှာ မပို့နိုင်ပါ (Offline ကို သုံးပါ)။'),
          const SizedBox(height: 4),
          OrSwitch(
            key: const Key('or-vision'),
            title: 'Vision Contact Sheet',
            sub: 'Server က 4x4 ပုံစာရွက် လုပ်ပြီး Gemini ကို ပို့မယ် (Gemini key လိုတယ်)',
            value: d.visionSheet,
            onChanged: c.busy ? null : (v) => c.update(d.copyWith(visionSheet: v)),
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('စာတန်း / မှတ်စု (မလိုရင် ကျော်)', style: TextStyle(color: OrColors.dim, fontSize: 13)),
              children: [OrText(key: const Key('or-notes-online'), value: d.notes, minLines: 3, maxLines: 8, fontSize: 12, hint: 'SRT / မှတ်စု ကူးထည့်', onChanged: (v) => c.update(d.copyWith(notes: v)))],
            ),
          ),
        ],
      );

  Widget _offline(OriginalDraft d) => OrCard(
        title: 'Offline (ဖုန်းထဲမှာပဲ)',
        icon: Icons.phone_android_rounded,
        children: [
          Row(children: [
            Expanded(child: FilledButton.icon(key: const Key('or-pick-video'), onPressed: c.busy ? null : c.pickLocalVideo, icon: const Icon(Icons.video_file_outlined), label: const Text('MP4 ရွေး'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(key: const Key('or-pick-srt'), onPressed: c.busy ? null : c.pickSrt, icon: const Icon(Icons.subtitles_outlined), label: const Text('.srt ရွေး'))),
          ]),
          if (d.localUri.isNotEmpty) OrHint('Video: ${d.localName.isEmpty ? d.localUri : d.localName}${d.localMs > 0 ? ' · ${(d.localMs / 60000).toStringAsFixed(1)} မိနစ်' : ''}'),
          if (d.srtName.isNotEmpty) OrHint('စာတန်း: ${d.srtName}'),
          const SizedBox(height: 12),
          OrText(key: const Key('or-notes'), value: d.notes, minLines: 3, maxLines: 8, fontSize: 12, hint: 'စာတန်း / ဇာတ်လမ်းမှတ်စု (.srt မရှိရင် ဒီမှာ ရိုက်ထည့်)', onChanged: (v) => c.update(d.copyWith(notes: v))),
          const SizedBox(height: 12),
          OutlinedButton.icon(key: const Key('or-sheet'), onPressed: c.busy || d.localUri.isEmpty ? null : c.makeContactSheet, icon: const Icon(Icons.grid_view_rounded), label: const Text('Generate 4x4 Contact Sheet')),
          if (c.sheetPath != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(File(c.sheetPath!), key: const Key('or-sheet-image'), fit: BoxFit.fitWidth, errorBuilder: (_, __, ___) => Container(height: 90, color: Colors.black, alignment: Alignment.center, child: const Text('ပုံ ပြလို့မရပါ', style: TextStyle(color: OrColors.faint, fontSize: 12)))),
            ),
            const SizedBox(height: 6),
            Row(children: [
              TextButton.icon(key: const Key('or-sheet-save'), onPressed: () => c.saveContactSheet(), icon: const Icon(Icons.save_alt_rounded, size: 18), label: const Text('သိမ်း / ပို့')),
            ]),
            const OrHint('ဒီပုံကို Gemini chat ထဲ ကိုယ်တိုင် attach လုပ်ပါ — Master Prompt မှာ ပုံပါတယ်ဆိုတဲ့ စာ ပါပြီးသား။'),
          ],
        ],
      );
}

/// Collapsible notes about the series: names, episode, nicknames, last summary and jokes. Saved on this phone per series.
class _SeriesCard extends StatelessWidget {
  const _SeriesCard({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) {
    final s = c.draft.series;
    final names = c.library.names;
    return Container(
      decoration: BoxDecoration(color: OrColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: OrColors.border)),
      child: Material(
        type: MaterialType.transparency,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const Key('or-series'),
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            leading: const Icon(Icons.menu_book_outlined, color: OrColors.accent, size: 20),
            title: const Text('Series Memory / Character Bible', style: TextStyle(color: OrColors.text, fontWeight: FontWeight.bold, fontSize: 15)),
            subtitle: Text(s.isEmpty ? 'ဇာတ်လမ်းတွဲအတွက် မှတ်စု (မလိုရင် ကျော်)' : '${s.seriesName.isEmpty ? '(အမည်မရှိ)' : s.seriesName} · EP ${s.episodeNumber}', style: const TextStyle(color: OrColors.faint, fontSize: 12)),
            children: [
              if (names.isNotEmpty) ...[
                Row(key: const ValueKey('or-series-saved-row'), children: [
                  const Text('သိမ်းထားတာ', style: TextStyle(color: OrColors.dim, fontSize: 12)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<String>(
                      key: const Key('or-series-pick'),
                      isExpanded: true,
                      isDense: true,
                      hint: const Text('ရွေးပါ', style: TextStyle(fontSize: 13)),
                      value: names.contains(s.seriesName) ? s.seriesName : null,
                      dropdownColor: OrColors.card,
                      underline: const SizedBox.shrink(),
                      style: const TextStyle(color: OrColors.text, fontSize: 13),
                      items: [for (final n in names) DropdownMenuItem(value: n, child: Text(n))],
                      onChanged: (v) => v == null ? null : c.selectSeries(v),
                    ),
                  ),
                  if (names.contains(s.seriesName)) IconButton(key: const Key('or-series-delete'), tooltip: 'ဖျက်', icon: const Icon(Icons.delete_outline_rounded, size: 18), onPressed: () => c.deleteSeries(s.seriesName)),
                ]),
                const SizedBox(height: 8),
              ],
              Row(key: const ValueKey('or-series-name-row'), children: [
                Expanded(flex: 3, child: OrText(key: const Key('or-series-name'), value: s.seriesName, label: 'Series အမည်', onChanged: (v) => c.setSeries(c.draft.series.copyWith(seriesName: v)))),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: OrText(
                    key: const Key('or-series-ep'),
                    value: '${s.episodeNumber}',
                    follow: false,
                    resetToken: c.seriesRevision,
                    label: 'Episode',
                    keyboard: TextInputType.number,
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      if (n != null && n >= 1) c.setSeries(c.draft.series.copyWith(episodeNumber: n));
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              OrText(
                key: const Key('or-series-nicks'),
                value: SeriesMemory.nicknamesText(s.characterNicknames),
                follow: false,
                resetToken: c.seriesRevision,
                label: 'ဇာတ်ကောင် နာမည်ပြောင် (တစ်ကြောင်းကို "နာမည် = နာမည်ပြောင်")',
                minLines: 2,
                maxLines: 6,
                fontSize: 13,
                onChanged: (v) => c.setSeries(c.draft.series.copyWith(characterNicknames: SeriesMemory.parseNicknames(v))),
              ),
              const SizedBox(height: 10),
              OrText(key: const Key('or-series-summary'), value: s.previousSummary, label: 'ပြီးခဲ့တဲ့ အပိုင်း အကျဉ်း', minLines: 2, maxLines: 6, fontSize: 13, onChanged: (v) => c.setSeries(c.draft.series.copyWith(previousSummary: v))),
              const SizedBox(height: 10),
              OrText(
                key: const Key('or-series-jokes'),
                value: s.runningJokes.join('\n'),
                follow: false,
                resetToken: c.seriesRevision,
                label: 'ထပ်ခါထပ်ခါ ပြောတဲ့ ဟာသ (တစ်ကြောင်းကို တစ်ခု)',
                minLines: 2,
                maxLines: 5,
                fontSize: 13,
                onChanged: (v) => c.setSeries(c.draft.series.copyWith(runningJokes: [for (final l in v.split('\n')) if (l.trim().isNotEmpty) l.trim()])),
              ),
              const OrHint('Series အမည် ရှိမှ ဒီဖုန်းထဲမှာ သိမ်းထားမယ် — နောက်အပိုင်းမှာ ပြန်ရွေးလို့ရတယ်။'),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ step 2

class _Step2 extends StatelessWidget {
  const _Step2({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) {
    final d = c.draft;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrCard(
        title: 'Storytelling Persona',
        icon: Icons.record_voice_over_outlined,
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              key: const Key('or-personas'),
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in kStorytellingPersonas)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('or-persona-${p.id}'),
                      label: Text('${p.emoji} ${p.label}'),
                      selected: d.personaId == p.id,
                      onSelected: c.busy ? null : (_) => c.update(d.copyWith(personaId: p.id)),
                    ),
                  ),
              ],
            ),
          ),
          if (d.personaId == 'custom') ...[
            const SizedBox(height: 10),
            OrText(key: const Key('or-custom'), value: d.customStyle, minLines: 2, maxLines: 5, fontSize: 13, hint: 'ကိုယ်ပိုင် စတိုင် (ဥပမာ — ရယ်စရာ၊ ဦးလေးကြီး လေသံ)', onChanged: (v) => c.update(d.copyWith(customStyle: v))),
          ],
        ],
      ),
      const SizedBox(height: 14),
      OrCard(
        title: 'Length & Style',
        icon: Icons.timer_outlined,
        children: [
          Row(children: [
            const Text('Target Recap Length', style: TextStyle(color: OrColors.dim, fontSize: 13)),
            const Spacer(),
            SegmentedButton<int>(
              key: const Key('or-length'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [for (final m in originalLengths) ButtonSegment(value: m, label: Text('$m min'))],
              selected: {d.lengthMin},
              onSelectionChanged: c.busy ? null : (s) => c.update(d.copyWith(lengthMin: s.first)),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            const Text('Target Language', style: TextStyle(color: OrColors.dim, fontSize: 13)),
            const Spacer(),
            DropdownButton<String>(
              key: const Key('or-lang'),
              value: d.language,
              isDense: true,
              dropdownColor: OrColors.card,
              underline: const SizedBox.shrink(),
              style: const TextStyle(color: OrColors.text),
              items: [for (final e in recapLanguages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: c.busy ? null : (v) => v == null ? null : c.update(d.copyWith(language: v)),
            ),
          ]),
          OrSwitch(key: const Key('or-cold'), title: 'Cold Open Hook', sub: 'အစမှာ အထွတ်အထိပ် ခဏတစ်ခု ပြပြီးမှ ပထမကနေ စပြောမယ်', value: d.coldOpen, onChanged: c.busy ? null : (v) => c.update(d.copyWith(coldOpen: v))),
          OrSwitch(key: const Key('or-dual'), title: 'Dual-Voice Banter', sub: 'main storyteller နဲ့ ဟာသပြောတဲ့ sidekick နှစ်ယောက် အလှည့်ကျ', value: d.dualVoice, onChanged: c.busy ? null : (v) => c.update(d.copyWith(dualVoice: v))),
        ],
      ),
      const SizedBox(height: 14),
      if (c.online)
        OrCard(title: 'Script', icon: Icons.auto_awesome_rounded, children: [
          FilledButton.icon(key: const Key('or-generate'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: c.busy ? null : c.analyzeOnline, icon: const Icon(Icons.auto_awesome_rounded), label: const Text('Generate Script')),
          if (c.geminiKey.isEmpty) const OrHint('⚠ Settings ထဲမှာ Gemini key မရှိသေးဘူး — Server က key မပါရင် ဇာတ်လမ်းမရေးဘဲ စာတန်းကိုပဲ အပိုင်းခွဲတယ်။ Server ကိုယ်တိုင်မှာ GEMINI_API_KEY ထည့်ထားရင် ရတယ်။'),
          if (d.scenes.isNotEmpty) OrHint('လက်ရှိ Scene ${d.scenes.length} ခု ရှိတယ် (ပြန် Generate လုပ်ရင် အစားထိုးမယ်)'),
        ])
      else
        OrCard(title: 'Gemini Chat Bridge', icon: Icons.swap_horiz_rounded, children: [
          FilledButton.icon(key: const Key('or-copy-prompt'), onPressed: c.copyPrompt, icon: const Icon(Icons.copy_rounded), label: const Text('Copy Master Prompt')),
          const OrHint('SRT ကို တိုချုံ့ပြီး Series Memory နဲ့ Contact Sheet မှတ်ချက်ပါ ထည့်ပေးတယ်။ Gemini chat မှာ paste → ပြန်ပေးတဲ့ JSON ကို ကူး။'),
          const SizedBox(height: 10),
          OutlinedButton.icon(key: const Key('or-paste-json'), onPressed: () => _pasteDialog(context), icon: const Icon(Icons.content_paste_rounded), label: const Text('Paste JSON')),
          if (d.scenes.isNotEmpty) OrHint('လက်ရှိ Scene ${d.scenes.length} ခု ရှိတယ်'),
        ]),
    ]);
  }

  Future<void> _pasteDialog(BuildContext context) async {
    // Not disposed on purpose: the dialog is still animating out when this returns.
    final box = TextEditingController();
    final clip = await c.readClipboard();
    if (clip != null && clip.contains('{')) box.text = clip.trim();
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: OrColors.card,
        title: const Text('Gemini JSON', style: TextStyle(color: OrColors.text, fontSize: 16)),
        content: TextField(key: const Key('or-paste-box'), controller: box, minLines: 6, maxLines: 10, style: const TextStyle(color: OrColors.text, fontSize: 12), decoration: const InputDecoration(hintText: 'Gemini ပြန်ပေးတဲ့ JSON ကို ဒီမှာ paste လုပ်ပါ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('မလုပ်တော့')),
          FilledButton(key: const Key('or-paste-go'), onPressed: () => Navigator.pop(ctx, true), child: const Text('ဖတ်မယ်')),
        ],
      ),
    );
    if (go == true) c.applyPastedJson(box.text);
  }
}

/// The Nara voice pickers of the offline mode: the main voice, and the sidekick one when Dual-Voice Banter is on.
List<NaraPicker> _naraPickers(OriginalRecapController c) {
  final d = c.draft;
  return [
    NaraPicker(key: 'or-nara-main', label: 'Main Storyteller', value: d.naraMain, onChanged: (v) => c.update(d.copyWith(naraMain: v))),
    if (d.dualVoice) NaraPicker(key: 'or-nara-side', label: 'Sidekick', value: d.naraSide, onChanged: (v) => c.update(d.copyWith(naraSide: v))),
  ];
}

// ------------------------------------------------------------------ step 3

class _Step3 extends StatelessWidget {
  const _Step3({required this.c});
  final OriginalRecapController c;

  @override
  Widget build(BuildContext context) {
    final d = c.draft;
    final voices = voicesOf(d.engine);
    Widget pick(String key, String label, String value, ValueChanged<String> on) => Row(children: [
          Text(label, style: const TextStyle(color: OrColors.dim, fontSize: 13)),
          const Spacer(),
          DropdownButton<String>(
            key: Key(key),
            value: voices.containsKey(value) ? value : voices.keys.first,
            isDense: true,
            dropdownColor: OrColors.card,
            underline: const SizedBox.shrink(),
            style: const TextStyle(color: OrColors.text, fontSize: 13),
            items: [for (final e in voices.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: c.busy ? null : (v) => v == null ? null : on(v),
          ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrCard(
        title: 'Voice Engine',
        icon: Icons.graphic_eq_rounded,
        children: [
          if (c.online) ...[
            SegmentedButton<String>(
              key: const Key('or-engine'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [for (final e in originalEngines.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {d.engine},
              onSelectionChanged: c.busy
                  ? null
                  : (s) {
                      final v = voicesOf(s.first);
                      c.update(d.copyWith(engine: s.first, mainVoice: v.keys.first, sidekickVoice: v.keys.last));
                    },
            ),
            const SizedBox(height: 10),
            pick('or-main-voice', 'Main Storyteller', d.mainVoice, (v) => c.update(d.copyWith(mainVoice: v))),
            if (d.dualVoice) pick('or-side-voice', 'Sidekick', d.sidekickVoice, (v) => c.update(d.copyWith(sidekickVoice: v))),
            const OrHint('Nara Mini v1 / Edge-TTS က Server (Colab) မှာ အသံထုတ်တာ။'),
          ] else ...[
            NaraVoiceCard(key: const Key('or-nara-card'), enabled: !c.busy, pickers: _naraPickers(c)),
            const OrHint('Offline မှာ Nara Mini v1 ကို ဖုန်းထဲမှာ run တယ် (Dual-Voice Banter လည်း Offline မှာ သုံးလို့ရတယ်)။ မဆွဲရသေးရင် ဖုန်း Text-to-speech ကို သုံးမယ် — sidekick ကို အသံ နည်းနည်းမြင့်ပြီး mood အလိုက် အမြန်နှုန်း အနည်းငယ် ပြောင်းတယ်။ Edge-TTS ကို Online မှာပဲ သုံးလို့ရတယ်။'),
          ],
        ],
      ),
      const SizedBox(height: 14),
      OrCard(
        title: 'Sound & Mood',
        icon: Icons.music_note_rounded,
        children: [
          OrSwitch(
            key: const Key('or-sfx'),
            title: 'Auto SFX',
            sub: c.online ? 'Server v2.1.0 မှာ sound effect မပါသေးလို့ မသုံးနိုင်ပါ' : 'Offline မှာ sound effect ဖိုင် မပါလို့ မသုံးနိုင်ပါ',
            value: d.autoSfx && !c.online,
            onChanged: null,
          ),
          OrSwitch(
            key: const Key('or-bgm'),
            title: 'Mood BGM',
            sub: c.online ? 'Server v2.1.0 မှာ BGM မပါသေးလို့ မသုံးနိုင်ပါ (Offline မှာ ကိုယ်ရွေးတဲ့ BGM တစ်ပုဒ် ထည့်လို့ရ)' : 'ကိုယ်ရွေးတဲ့ BGM တစ်ပုဒ်ကို အသံပြောနေစဉ် အဆင့်နိမ့်ပြီး ထည့်မယ်',
            value: d.moodBgm && !c.online,
            onChanged: c.busy || c.online ? null : (v) => c.update(d.copyWith(moodBgm: v)),
          ),
          if (!c.online && d.moodBgm)
            Row(children: [
              OutlinedButton.icon(key: const Key('or-pick-bgm'), onPressed: c.busy ? null : c.pickBgmTrack, icon: const Icon(Icons.library_music_outlined, size: 18), label: Text(c.bgm == null ? 'BGM ရွေး' : c.bgm!.name, overflow: TextOverflow.ellipsis)),
              if (c.bgm != null) IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: c.clearBgm),
            ]),
        ],
      ),
      const SizedBox(height: 14),
      Container(
        decoration: BoxDecoration(color: OrColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: OrColors.border)),
        child: Material(
          type: MaterialType.transparency,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('or-advanced'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              title: const Text('Advanced', style: TextStyle(color: OrColors.text, fontWeight: FontWeight.bold, fontSize: 15)),
              children: [
                OrSwitch(key: const Key('or-subs'), title: 'စာတန်း ထည့်မယ်', sub: 'Commentator စာသားကို ဗီဒီယိုပေါ် ရိုက်ထည့်', value: d.burnSubtitles, onChanged: c.busy ? null : (v) => c.update(d.copyWith(burnSubtitles: v))),
                OrSwitch(key: const Key('or-blur'), title: 'Lower-Third Soft Blur', sub: 'အောက်ခြေ ၁၄% ကို ဖျော့ထားမယ်', value: d.blurLowerThird, onChanged: c.busy ? null : (v) => c.update(d.copyWith(blurLowerThird: v))),
                OrSwitch(key: const Key('or-color'), title: 'Subtle Color Enhancement', sub: 'အရောင် အနည်းငယ် ပြေပြစ်အောင်', value: d.enhanceColor, onChanged: c.busy ? null : (v) => c.update(d.copyWith(enhanceColor: v))),
              ],
            ),
          ),
        ),
      ),
      const OrHint('မှတ်ချက် — တစ်ဦးတစ်ယောက်ရဲ့ video ကို သုံးရင် ကိုယ်ပိုင် commentary / ဝေဖန်ချက် / ဇာတ်လမ်းအကျဉ်း ပါမှ Fair Use နဲ့ ပိုနီးစပ်တယ်။ ပိုင်ရှင်ရဲ့ ခွင့်ပြုချက် / platform စည်းမျဉ်းကို ကိုယ်တိုင် စစ်ပါ။'),
    ]);
  }
}
