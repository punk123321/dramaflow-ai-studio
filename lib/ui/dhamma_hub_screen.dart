import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/dhamma.dart';
import '../core/theme.dart';
import '../data/handoff_repo.dart';
import '../data/news_video_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/dhamma_channel.dart';
import '../platform/dhamma_url_client.dart';
import '../platform/handoff_channel.dart';
import 'dhamma_offline_screen.dart';

/// Dhamma Studio Hub Pro: the user's own web app (served from their Colab through a Cloudflare tunnel) shown full screen.
/// The page itself is not redrawn here, so it looks and works exactly as in a browser. This screen only adds what a phone
/// needs around it: the server address bar with one-tap paste, a screen that stays awake, the Back button handed to the
/// page first, and downloads saved into the Downloads folder.
class DhammaHubScreen extends StatefulWidget {
  const DhammaHubScreen({super.key});

  @override
  State<DhammaHubScreen> createState() => _DhammaHubScreenState();
}

class _DhammaHubScreenState extends State<DhammaHubScreen> {
  static const _pid = -1;
  static const _kind = 'dhamma_url';
  final _docs = HandoffRepo();
  final _field = TextEditingController();
  InAppWebViewController? _web;
  String? _url; // the saved server address (null = none yet)
  bool _loaded = false;
  bool _bar = true; // the address bar is shown
  double _progress = 0;
  String? _error;
  int _reloadKey = 0;

  @override
  void initState() {
    super.initState();
    DhammaChannel.keepScreenOn(true);
    _load();
  }

  @override
  void dispose() {
    DhammaChannel.keepScreenOn(false);
    _field.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    String? saved;
    try {
      saved = await _docs.getDoc(_pid, _kind);
    } catch (_) {}
    var u = saved == null ? null : normalizeServerUrl(saved);
    // The DramaFlow backend that is already saved for the other modules knows where Dhamma runs (a Colab restart gives a new
    // address each time): take it from there, and keep the old / pasted one only when the backend cannot say.
    String? auto;
    try {
      auto = await fetchDhammaUrl(await NewsVideoRepo().load());
    } catch (_) {}
    if (auto != null && auto != u) {
      u = auto;
      try {
        await _docs.setDoc(_pid, _kind, auto);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _url = u;
      _field.text = u ?? '';
      _bar = u == null;
      _loaded = true;
    });
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Saves and opens [raw] (what is in the box, or what was just pasted).
  Future<void> _open(String raw) async {
    final u = normalizeServerUrl(raw);
    if (u == null) {
      _say('https:// နဲ့ စတဲ့ လိပ်စာ မဟုတ်ဘူး — Colab ထဲက https://….trycloudflare.com ကို ထည့်ပါ');
      return;
    }
    if (!isTunnelUrl(u)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('trycloudflare.com မဟုတ်ဘူး'),
          content: Text('$u\n\nဒီ website ထဲမှာ သင့် PIN နဲ့ ဖိုင်တွေ ထည့်မှာမို့ ကိုယ်ပိုင် server ဖြစ်မှ ဆက်သွားပါ။'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('မသွားဘူး')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ကိုယ့် server ပါ၊ ဆက်သွား')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await _docs.setDoc(_pid, _kind, u);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _url = u;
      _field.text = u;
      _error = null;
      _progress = 0;
      _bar = false;
      _reloadKey++;
    });
  }

  /// One tap: read the clipboard, and open it when it holds a usable address.
  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isEmpty) {
      _say('Clipboard ထဲ စာ မရှိဘူး — Colab ထဲက URL ကို အရင် Copy လုပ်ပါ');
      return;
    }
    setState(() => _field.text = t);
    await _open(t);
  }

  void _reload() {
    final c = _web;
    if (c == null || _url == null) return;
    setState(() => _error = null);
    c.reload();
  }

  /// The Back button: the page gets it first (it closes an open window, or goes back a step 4 → 3 → 2 → 1); only when the
  /// page has nothing to go back to does this screen close.
  Future<void> _back() async {
    final c = _web;
    if (c != null && _url != null && _error == null) {
      try {
        final r = await c.evaluateJavascript(source: "(typeof window.handleMobileBack === 'function') ? window.handleMobileBack() : false");
        if (r == true) return;
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop();
  }

  // ---- downloads ----
  Future<void> _download(DownloadStartRequest req) async {
    final url = req.url.toString();
    var suggested = req.suggestedFilename ?? '';
    final c = _web;
    if (c != null) {
      // the page's own `download=` name (lost by Android for data: links)
      try {
        final n = await c.evaluateJavascript(source: "(function(){var n = window.__dfDownloadName || ''; window.__dfDownloadName = ''; return n;})()");
        if (n is String && n.trim().isNotEmpty) suggested = n;
      } catch (_) {}
    }
    final mime = req.mimeType ?? '';
    try {
      if (url.startsWith('data:')) {
        final d = parseDataUrl(url);
        if (d == null) {
          _say('ဖိုင်ကို ဖတ်မရဘူး');
          return;
        }
        await _saveBytes(d.bytes, safeDownloadName(suggested: suggested, url: '', mime: d.mime), d.mime);
      } else if (url.startsWith('blob:')) {
        if (c == null) return;
        final r = await c.callAsyncJavaScript(
          functionBody: '''
            const r = await fetch(url);
            const b = await r.blob();
            return await new Promise((res, rej) => { const f = new FileReader(); f.onload = () => res(f.result); f.onerror = () => rej(f.error); f.readAsDataURL(b); });
          ''',
          arguments: {'url': url},
        );
        final v = r?.value;
        final d = v is String ? parseDataUrl(v) : null;
        if (d == null) {
          _say('ဖိုင်ကို ဖတ်မရဘူး${r?.error == null ? '' : ': ${r!.error}'}');
          return;
        }
        await _saveBytes(d.bytes, safeDownloadName(suggested: suggested, url: '', mime: d.mime), d.mime);
      } else if (url.startsWith('https://') || url.startsWith('http://')) {
        final name = safeDownloadName(suggested: suggested, url: url, mime: mime);
        await DhammaChannel.downloadUrl(url, name, mime);
        _say('Download စပြီ — $name (Downloads folder ထဲ၊ notification မှာ ကြည့်လို့ရ)');
      } else {
        _say('ဒီလိပ်စာကို download မလုပ်နိုင်ဘူး');
      }
    } on PlatformException catch (e) {
      _say('Download မရဘူး: ${e.message ?? e.code}');
    } catch (e) {
      _say('Download မရဘူး: $e');
    }
  }

  Future<void> _saveBytes(Uint8List bytes, String name, String mime) async {
    try {
      final saved = await DhammaChannel.saveBytes(bytes, name, mime);
      _say('Downloads ထဲ သိမ်းပြီး ✓ (${saved ?? name})');
    } on PlatformException catch (e) {
      if (e.code != 'use_export') rethrow;
      // Android 9 and older: let the person choose where to save
      final tmp = File('${Directory.systemTemp.path}/${DateTime.now().millisecondsSinceEpoch}_$name');
      try {
        await tmp.writeAsBytes(bytes);
        final ok = await AudioChannel.export(tmp.path, name, mime.isEmpty ? 'application/octet-stream' : mime);
        if (ok == true) _say('$name သိမ်းပြီး ✓');
      } finally {
        try {
          if (tmp.existsSync()) tmp.deleteSync();
        } catch (_) {}
      }
    }
  }

  // ---- screen ----
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dhamma Studio Hub'),
          actions: [
            IconButton(
              tooltip: 'ဖုန်းပေါ်မှာပဲ ထုတ် (Offline)',
              icon: const Icon(Icons.phone_android_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DhammaOfflineScreen())),
            ),
            IconButton(tooltip: 'Server လိပ်စာ', icon: Icon(_bar ? Icons.keyboard_arrow_up_rounded : Icons.link_rounded), onPressed: () => setState(() => _bar = !_bar)),
            IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh_rounded), onPressed: _url == null ? null : _reload),
          ],
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                if (_bar) _addressBar(),
                if (_url != null && _progress < 1) LinearProgressIndicator(value: _progress > 0 ? _progress : null, minHeight: 3),
                if (_error != null) _errorBar(),
                Expanded(child: _url == null ? _empty() : _webView(_url!)),
              ]),
      ),
    );
  }

  Widget _addressBar() => Container(
        color: DfColors.surface,
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _field,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.go,
              onSubmitted: _open,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Colab server URL',
                hintText: 'https://xxxx.trycloudflare.com',
              ),
            ),
          ),
          IconButton(tooltip: 'Clipboard က paste ပြီး ဖွင့်', icon: const Icon(Icons.content_paste_go_rounded), onPressed: _paste),
          IconButton(tooltip: 'သိမ်းပြီး ဖွင့်', icon: const Icon(Icons.arrow_forward_rounded), onPressed: () => _open(_field.text)),
        ]),
      );

  Widget _errorBar() => Container(
        width: double.infinity,
        color: DfColors.danger.withValues(alpha: 0.14),
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Row(children: [
          Expanded(child: Text('ဖွင့်မရဘူး: $_error\nColab က ပိတ်သွားရင် URL အသစ်ထွက်မယ် — Launcher cell ကို ပြန် run ပြီး ဒီစာမျက်နှာကို ပြန်ဖွင့်ပါ (Backend ကနေ အလိုလို ယူမယ်၊ မရရင် Copy ပြီး 📋 နှိပ်ပါ)', style: const TextStyle(fontSize: 12.5, color: DfColors.danger))),
          TextButton(onPressed: _reload, child: const Text('Reload')),
        ]),
      );

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.self_improvement_rounded, size: 56, color: DfColors.accent),
            const SizedBox(height: 14),
            const Text('DramaFlow Backend ကနေ Dhamma လိပ်စာ မရသေးဘူး။ all-in-one Colab notebook ကို run ပြီး Backend ကွက် (Recap/Studio မှာ) ထည့်ထားရင် အလိုလို ရမယ် — ဒါမှမဟုတ် Colab မှာ ထွက်လာတဲ့ https://….trycloudflare.com လိပ်စာကို Copy လုပ်ပါ။', textAlign: TextAlign.center),
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_go_rounded), label: const Text('Clipboard က Paste ပြီး ဖွင့်မယ်')),
          ]),
        ),
      );

  Widget _webView(String url) => InAppWebView(
        key: ValueKey('$url#$_reloadKey'),
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialUserScripts: UnmodifiableListView<UserScript>([
          UserScript(source: dhammaPageScript, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
        ]),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          domStorageEnabled: true,
          databaseEnabled: true,
          mediaPlaybackRequiresUserGesture: false,
          useOnDownloadStart: true,
          useShouldOverrideUrlLoading: true,
          supportMultipleWindows: false,
          javaScriptCanOpenWindowsAutomatically: false,
          supportZoom: false,
          allowFileAccess: false,
          allowContentAccess: true,
          mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
        ),
        onWebViewCreated: (c) => _web = c,
        onProgressChanged: (c, p) {
          if (mounted) setState(() => _progress = p / 100);
        },
        onLoadStop: (c, u) {
          if (mounted && _error != null) setState(() => _error = null);
        },
        onReceivedError: (c, request, error) {
          if ((request.isForMainFrame ?? false) && mounted) setState(() => _error = error.description);
        },
        shouldOverrideUrlLoading: (c, action) async {
          final u = action.request.url?.toString() ?? '';
          final web = u.startsWith('http://') || u.startsWith('https://');
          if (web && !sameHost(url, u)) {
            // a link to another site opens in the phone's browser, never inside the page that holds the PIN
            HandoffChannel.openUrl(u);
            return NavigationActionPolicy.CANCEL;
          }
          return NavigationActionPolicy.ALLOW;
        },
        onDownloadStartRequest: (c, req) => _download(req),
      );
}
