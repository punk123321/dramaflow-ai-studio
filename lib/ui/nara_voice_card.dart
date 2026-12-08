// "Offline Burmese Voice (Nara Mini v1)": which voice(s) to narrate with, a download button with a progress bar and a Ready badge.
// Used in Step 3 (Voice) of Original Recap Studio and in Recap to Recap's Offline mode.
//
// Nara Mini v1 © Nara contributors, https://naraaudio.app — Apache License 2.0.
import 'package:flutter/material.dart';

import '../core/nara/nara_voice.dart';
import '../platform/nara_mini_model_manager.dart';

class NaraPicker {
  const NaraPicker({required this.key, required this.label, required this.value, required this.onChanged});
  final String key;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
}

class NaraVoiceCard extends StatefulWidget {
  const NaraVoiceCard({super.key, required this.pickers, this.manager, this.enabled = true});

  /// One dropdown per voice the screen needs (Recap to Recap: one; Original: main + sidekick when Dual-Voice is on).
  final List<NaraPicker> pickers;
  final NaraMiniModelManager? manager;
  final bool enabled;

  @override
  State<NaraVoiceCard> createState() => _NaraVoiceCardState();
}

class _NaraVoiceCardState extends State<NaraVoiceCard> {
  late final NaraMiniModelManager _m = widget.manager ?? NaraMiniModelManager.instance;

  @override
  void initState() {
    super.initState();
    _m.refresh();
  }

  List<NaraVoice> get _wanted => [for (final p in widget.pickers) NaraVoice.fromId(p.value) ?? NaraVoice.koBanyar];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _m,
      builder: (context, _) {
        final wanted = _wanted.toSet();
        final ready = wanted.every(_m.isReady);
        final busy = _m.busy;
        final failed = _m.phase == NaraPhase.error;
        Widget badge() {
          final (text, color) = busy
              ? ('ဆွဲနေတယ်…', Colors.amberAccent)
              : ready
                  ? ('Ready ✓ Installed', Colors.greenAccent)
                  : ('မဆွဲရသေးပါ', Colors.orangeAccent);
          return Container(
            key: const Key('nara-badge'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(20)),
            child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          );
        }

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x33FFFFFF))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.record_voice_over_rounded, size: 18, color: Colors.white70),
              const SizedBox(width: 8),
              const Expanded(child: Text('Offline မြန်မာအသံ (Nara Mini v1)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13))),
              badge(),
            ]),
            const SizedBox(height: 8),
            for (final p in widget.pickers)
              Row(children: [
                Text(p.label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const Spacer(),
                DropdownButton<String>(
                  key: Key(p.key),
                  value: NaraVoice.fromId(p.value)?.id ?? NaraVoice.koBanyar.id,
                  isDense: true,
                  dropdownColor: const Color(0xFF22232B),
                  underline: const SizedBox.shrink(),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: [
                    for (final v in NaraVoice.values)
                      DropdownMenuItem(value: v.id, child: Text('${v.label}${_m.isReady(v) ? '  ✓' : ''}')),
                  ],
                  onChanged: widget.enabled && !busy ? (v) => v == null ? null : p.onChanged(v) : null,
                ),
              ]),
            const SizedBox(height: 6),
            if (busy || _m.phase == NaraPhase.verifying) ...[
              LinearProgressIndicator(key: const Key('nara-progress'), value: _m.progress <= 0 ? null : _m.progress),
              const SizedBox(height: 6),
            ],
            if (_m.message.isNotEmpty && (busy || failed || _m.phase == NaraPhase.done))
              Text(_m.message, key: const Key('nara-message'), style: TextStyle(color: failed ? Colors.redAccent : Colors.white60, fontSize: 12)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('nara-download'),
                  onPressed: !widget.enabled || busy || ready ? null : () => _m.download(wanted),
                  icon: Icon(ready ? Icons.check_circle_outline_rounded : Icons.download_rounded, size: 18),
                  label: Text(ready ? 'Offline Burmese Voice ထည့်ပြီးပါပြီ' : 'Download Offline Burmese Voice (Nara Mini v1)', maxLines: 2, textAlign: TextAlign.center),
                ),
              ),
              if (busy) IconButton(key: const Key('nara-cancel'), tooltip: 'ရပ်မယ်', onPressed: _m.cancel, icon: const Icon(Icons.close_rounded, size: 20)),
            ]),
            const SizedBox(height: 6),
            const Text(
              'တစ်ခါဆွဲထားရင် အင်တာနက်မလိုဘဲ ဖုန်းထဲမှာ အသံထုတ်တယ် (Wi-Fi သုံးပါ၊ ဖိုင်အရွယ်အစားကို ဆွဲတဲ့အခါ ပြမယ်)။ မဆွဲရသေးရင် ဖုန်း Text-to-speech ကို သုံးမယ် — Burmese အသံ မရှိရင် မရပါ။ English စာလုံးတွေကို Offline မှာ မဖတ်နိုင်သေးပါ။',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(height: 4),
            const Text('Nara Mini v1 © Nara contributors · Apache 2.0 · naraaudio.app', style: TextStyle(color: Colors.white38, fontSize: 10)),
          ]),
        );
      },
    );
  }
}
