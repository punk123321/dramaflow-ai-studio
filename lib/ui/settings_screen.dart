import 'package:flutter/material.dart';

import '../core/assembly.dart';
import '../core/backend_link.dart';
import '../core/news_video.dart';
import '../core/gemini_tts.dart';
import '../core/theme.dart';
import '../data/ai_settings_repo.dart';
import '../data/assembly_settings_repo.dart';
import '../data/backend_link_repo.dart';
import '../data/news_video_repo.dart';
import '../platform/backend_check.dart';
import 'backup_screen.dart';
import 'widgets.dart';

/// App-wide settings: the optional Gemini key, backup, and a short "about".
/// Only things that really exist are shown (no language/theme switches yet).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _repo = AiSettingsRepo();
  final _keyC = TextEditingController();
  final _modelC = TextEditingController();
  final _asmRepo = AssemblySettingsRepo();
  final _asmKeyC = TextEditingController();
  final _asmLangC = TextEditingController();
  AssemblySettings _asm = const AssemblySettings();
  GeminiTtsSettings _ai = const GeminiTtsSettings();
  bool _loaded = false;

  // The one Colab address (Recap, News Video, Shorts Studio and Dhamma Studio all use it) and the stock-footage keys.
  final _linkRepo = BackendLinkRepo();
  final _linkC = TextEditingController();
  BackendLink? _link;
  BackendStatus? _status;
  bool _checking = false;
  final _newsRepo = NewsVideoRepo();
  NewsVideoSettings _news = const NewsVideoSettings();
  final _stockC = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keyC.dispose();
    _modelC.dispose();
    _asmKeyC.dispose();
    _asmLangC.dispose();
    _linkC.dispose();
    for (final c in _stockC.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final s = await _repo.load();
    final a = await _asmRepo.load();
    BackendLink? link;
    var news = const NewsVideoSettings();
    try {
      link = await _linkRepo.load();
      news = await _newsRepo.load();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _link = link;
      _linkC.text = link == null ? '' : '${link.base}#${link.token}';
      _news = news;
      for (final e in stockProviders.entries) {
        if (e.value.needsKey) _stockC[e.key] = TextEditingController(text: news.keys[e.key] ?? '');
      }
      _asm = a;
      _asmKeyC.text = a.apiKey;
      _asmLangC.text = a.language;
      _ai = s;
      _keyC.text = s.apiKey;
      _modelC.text = s.model;
      _loaded = true;
    });
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save({bool clearKey = false}) async {
    final model = _modelC.text.trim().isEmpty ? defaultTtsModel : _modelC.text.trim();
    final next = _ai.copyWith(apiKey: clearKey ? '' : _keyC.text.trim(), model: model);
    await _repo.save(next);
    if (!mounted) return;
    if (clearKey) _keyC.clear();
    setState(() => _ai = next);
    _say(clearKey ? 'Key ကို ဖျက်ပြီးပါပြီ။' : 'သိမ်းပြီးပါပြီ။');
  }

  Future<void> _saveAsm({bool clearKey = false}) async {
    final next = _asm.copyWith(apiKey: clearKey ? '' : _asmKeyC.text.trim(), language: _asmLangC.text.trim());
    await _asmRepo.save(next);
    if (!mounted) return;
    if (clearKey) _asmKeyC.clear();
    setState(() => _asm = next);
    _say(clearKey ? 'AssemblyAI key ကို ဖျက်ပြီးပါပြီ။' : 'သိမ်းပြီးပါပြီ။');
  }

  Future<void> _saveLink() async {
    final l = parseBackendLink(_linkC.text);
    if (l == null) {
      _say('URL#TOKEN တစ်ကြောင်းလုံး ထည့်ပါ (https://….trycloudflare.com#… ပုံစံ)');
      return;
    }
    try {
      await _linkRepo.save(l);
      final news = await _newsRepo.load();
      if (!mounted) return;
      setState(() {
        _link = l;
        _news = news;
        _status = null;
      });
      _say('သိမ်းပြီး — Recap၊ News Video၊ Shorts၊ Dhamma လေးခုလုံး ဒီ address ကို သုံးမယ်။');
    } catch (e) {
      _say('သိမ်းလို့မရပါ: $e');
    }
  }

  Future<void> _checkLink() async {
    final l = _link;
    if (l == null || _checking) return;
    setState(() {
      _checking = true;
      _status = null;
    });
    final r = await checkBackendLink(l);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _status = r;
    });
  }

  Future<void> _saveStockKeys() async {
    final keys = {..._news.keys};
    for (final e in _stockC.entries) {
      final v = e.value.text.trim();
      if (v.isEmpty) {
        keys.remove(e.key);
      } else {
        keys[e.key] = v;
      }
    }
    final next = _news.copyWith(keys: keys);
    await _newsRepo.save(next);
    if (!mounted) return;
    setState(() => _news = next);
    _say('သိမ်းပြီးပါပြီ။');
  }

  Widget _statusChip(String label, bool? up) {
    final color = up == null ? DfColors.muted : (up ? DfColors.ok : DfColors.danger);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99), border: Border.all(color: color.withValues(alpha: 0.5))),
      child: Text('${up == null ? '·' : (up ? '✓' : '✗')} $label', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    return DfScaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                const SectionTitle('Colab Backend'),
                _Card(
                  key: const Key('backendCard'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.cloud_rounded, color: DfColors.cyan),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('Backend address (တစ်ခုတည်း)', style: TextStyle(fontWeight: FontWeight.w600))),
                          Text(_link != null ? '✓ ထည့်ထား' : 'မထည့်ရသေး', style: TextStyle(color: _link != null ? DfColors.ok : DfColors.muted, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Colab notebook ရဲ့ Launcher cell ထုတ်ပေးတဲ့ URL#TOKEN တစ်ကြောင်းကို ဒီမှာပဲ ထည့်ပါ။ Recap၊ Creator Studio၊ Nursery၊ News Video၊ Shorts Studio၊ Dhamma Studio အားလုံး ဒါကို သုံးမယ် — တခြားနေရာမှာ ထပ်ထည့်စရာ မလိုပါဘူး။ Colab ပြန်စတင်ရင် address အသစ် ထွက်မယ်၊ ဒီမှာ ပြန်ထည့်ပါ။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('backendField'),
                        controller: _linkC,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(labelText: 'https://….trycloudflare.com#TOKEN'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: FilledButton(key: const Key('backendSave'), onPressed: _saveLink, child: const Text('သိမ်းမယ်'))),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            key: const Key('backendCheck'),
                            onPressed: (_link == null || _checking) ? null : _checkLink,
                            child: Text(_checking ? 'စစ်နေတယ်…' : 'စစ်ကြည့်မယ်'),
                          ),
                        ],
                      ),
                      if (_link != null) ...[
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          _statusChip('Recap', st?.recap),
                          _statusChip('News Video', st?.news),
                          _statusChip('Shorts', st?.shorts),
                          _statusChip('Dhamma', st?.dhamma),
                          _statusChip('Recap to Recap', st?.r2r),
                          _statusChip('Original Recap', st?.original),
                        ]),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        'Address နဲ့ token ကို ဒီဖုန်းထဲမှာပဲ သိမ်းတယ် (Backup ထဲ မပါ)။ ✗ ပြတဲ့ server က Launcher မှာ ပိတ်ထားတာ (START_…) ဒါမှမဟုတ် မစတင်နိုင်တာ ဖြစ်နိုင်တယ်။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const SectionTitle('AI Providers'),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome_rounded, color: DfColors.accent),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('Gemini API (လိုချင်မှ သုံးမယ်)', style: TextStyle(fontWeight: FontWeight.w600))),
                          Text(
                            _ai.ready ? '✓ ထည့်ထား' : 'မထည့်ရသေး',
                            style: TextStyle(color: _ai.ready ? DfColors.ok : DfColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'မထည့်လည်း ရပါတယ်။ ဖုန်း TTS၊ Mic၊ Gemini app ထဲ copy/paste နဲ့ အရင်အတိုင်း သုံးလို့ရပါတယ်။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _keyC,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(labelText: 'API key (Google AI Studio က ယူ)'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _modelC,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Model နာမည်'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: FilledButton(onPressed: () => _save(), child: const Text('သိမ်းမယ်'))),
                          if (_ai.apiKey.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            OutlinedButton(onPressed: () => _save(clearKey: true), child: const Text('Key ဖျက်')),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Key ကို ဒီဖုန်းထဲ app ရဲ့ သီးသန့်နေရာမှာ စာသားအတိုင်း သိမ်းတယ် (Backup ထဲ မပါ)။ '
                        'Gemini API သုံးတဲ့အခါ စာသားကို Google ဆီ ပို့ပါတယ်။ Billing မဖွင့်ရင် 403 ပြနိုင်ပါတယ်။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.graphic_eq_rounded, color: DfColors.cyan),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('AssemblyAI (အသံ → SRT၊ လိုချင်မှ)', style: TextStyle(fontWeight: FontWeight.w600))),
                          Text(
                            _asm.hasKey ? '✓ ထည့်ထား' : 'မထည့်ရသေး',
                            style: TextStyle(color: _asm.hasKey ? DfColors.ok : DfColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Subtitle Studio ထဲက ဗီဒီယိုအသံကနေ SRT ထုတ်ဖို့ပါ။ မထည့်လည်း ရပါတယ်။ Signup မှာ free credit ပေးပါတယ်၊ ကုန်ရင် ငွေပေးရပါမယ်။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _asmKeyC,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(labelText: 'API key (assemblyai.com က ယူ)'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _asmLangC,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'ဘာသာစကား code (zh = တရုတ်၊ en၊ my၊ ဗလာ = အလိုအလျောက်)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: FilledButton(onPressed: () => _saveAsm(), child: const Text('သိမ်းမယ်'))),
                          if (_asm.hasKey) ...[
                            const SizedBox(width: 8),
                            OutlinedButton(onPressed: () => _saveAsm(clearKey: true), child: const Text('Key ဖျက်')),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Key ကို ဒီဖုန်းထဲမှာပဲ သိမ်းတယ် (Backup ထဲ မပါ)။ ဗီဒီယိုထဲက အသံကိုပဲ AssemblyAI ဆီ ပို့ပါတယ် (အသံကို သီးသန့်ဖြတ်လို့ မရရင် ဗီဒီယိုတစ်ခုလုံး)။ '
                        'တခြားသူပိုင်တဲ့ ဇာတ်ကားအသံကို ပို့တာမို့ သူတို့ရဲ့ စည်းကမ်းကို ကိုယ်တိုင် စစ်ပါ။ မြန်မာအသံက တိကျမှု နိမ့်ပါတယ်။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  key: const Key('stockCard'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: const [
                        Icon(Icons.photo_library_rounded, color: DfColors.pink),
                        SizedBox(width: 10),
                        Expanded(child: Text('သတင်းဗီဒီယို ပုံ/ဗီဒီယို key များ (လိုချင်မှ)', style: TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                      const SizedBox(height: 4),
                      const Text('Pexels၊ Pixabay၊ Unsplash က background ယူချင်မှ။ ဘာမှ မထည့်လည်း Wikimedia နဲ့ အလုပ်လုပ်ပါတယ်။', style: TextStyle(color: DfColors.muted, fontSize: 12)),
                      for (final e in stockProviders.entries)
                        if (e.value.needsKey && _stockC[e.key] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: TextField(
                              controller: _stockC[e.key],
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(labelText: e.value.title),
                            ),
                          ),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _saveStockKeys, child: const Text('သိမ်းမယ်')),
                    ],
                  ),
                ),
                const SectionTitle('Data'),
                _Card(
                  // The card paints a background, so the tile needs its own Material for its ripple to show.
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.backup_rounded, color: DfColors.accent),
                      title: const Text('Backup / Restore'),
                      subtitle: const Text('Project တွေ သိမ်း/ပြန်ယူ', style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupScreen())),
                    ),
                  ),
                ),
                const SectionTitle('About'),
                const _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DramaFlow AI Studio', style: TextStyle(fontWeight: FontWeight.w700)),
                      SizedBox(height: 4),
                      Text(
                        'Project၊ script၊ အသံ အားလုံး ဒီဖုန်းထဲမှာပဲ သိမ်းတယ်။ မူရင်းဗီဒီယိုဖိုင်ကို ဘယ်တော့မှ မပြင်ပါဘူး။',
                        style: TextStyle(color: DfColors.muted, fontSize: 12),
                      ),
                      SizedBox(height: 10),
                      Text('Offline Burmese voice', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      SizedBox(height: 4),
                      Text(
                        'Uses Nara Mini v1 by Nara contributors, a Kokoro-based Burmese and English speech model.\n'
                        'https://naraaudio.app — https://huggingface.co/YeeNyunn/nara-mini-v1\n'
                        'Licensed under Apache 2.0; see the accompanying LICENSE and NOTICE (third_party/nara-mini-v1). '
                        'The voice files are downloaded on your request, not bundled in the app. The Burmese text-to-phoneme code in the app is a Dart translation of the model\'s Python frontend.',
                        key: Key('nara-attribution'),
                        style: TextStyle(color: DfColors.muted, fontSize: 11, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: DfGradients.glass,
        color: DfColors.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: DfColors.glassEdge),
      ),
      child: child,
    );
  }
}
