/// Small pure helpers for the Dhamma Studio Hub screen (the user's own Colab web app shown in a WebView):
/// reading the pasted server address, choosing a safe file name for a download, and reading `data:` links.
/// Plain text work, tested without a phone.
library;

import 'dart:convert';
import 'dart:typed_data';

/// The address the person pasted (a whole sentence is fine: the first web address in it is used), made ready to load:
/// trimmed, `https://` added when missing, no `#fragment`. Returns null when it is not a usable https address
/// (plain http is refused, because the page carries the person's access PIN).
String? normalizeServerUrl(String raw) {
  var t = raw.trim();
  if (t.isEmpty) return null;
  final found = RegExp(r'https?://[^\s<>"' "'" r']+', caseSensitive: false).firstMatch(t);
  if (found != null) {
    t = found.group(0)!;
  } else {
    if (t.contains(RegExp(r'\s'))) return null;
    if (t.contains('://')) return null; // some other scheme (ftp:, file:, ...)
    t = 'https://$t';
  }
  t = t.replaceAll(RegExp(r'[.,;)\]]+$'), '');
  final u = Uri.tryParse(t);
  if (u == null || u.scheme.toLowerCase() != 'https' || u.host.isEmpty || !u.host.contains('.')) return null;
  if (u.userInfo.isNotEmpty) return null; // https://user:pass@host tricks
  return u.removeFragment().toString();
}

/// True for the free Cloudflare tunnel addresses Colab prints (`https://xxxx.trycloudflare.com`).
bool isTunnelUrl(String url) {
  final h = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return h == 'trycloudflare.com' || h.endsWith('.trycloudflare.com');
}

/// True when [url] is on the same host as [base] (links to other hosts are opened outside the app).
bool sameHost(String base, String url) {
  final a = Uri.tryParse(base)?.host.toLowerCase() ?? '';
  final b = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return a.isNotEmpty && a == b;
}

const _mimeExt = <String, String>{
  'video/mp4': '.mp4',
  'application/zip': '.zip',
  'application/x-zip-compressed': '.zip',
  'image/png': '.png',
  'image/jpeg': '.jpg',
  'image/webp': '.webp',
  'audio/mpeg': '.mp3',
  'audio/wav': '.wav',
  'application/x-subrip': '.srt',
  'text/plain': '.txt',
};

/// A file name that is safe to create in the Downloads folder: no folders, no odd characters, not empty, not too long, and
/// with an extension that fits [mime] when the name has none. [suggested] is the page's `download=` name or the server's
/// Content-Disposition name; when it is empty the last part of [url] is used (never the `?pin=` part).
String safeDownloadName({String suggested = '', String url = '', String mime = ''}) {
  var n = suggested.trim();
  if (n.isEmpty) {
    final u = Uri.tryParse(url);
    if (u != null && u.pathSegments.isNotEmpty) n = u.pathSegments.last;
  }
  try {
    n = Uri.decodeComponent(n);
  } catch (_) {}
  n = n.split('/').last.split('\\').last;
  n = n.replaceAll(RegExp(r'[\x00-\x1F\x7F:*?"<>|]'), '_').trim();
  n = n.replaceAll(RegExp(r'^\.+'), '').trim();
  if (n.isEmpty) n = 'dhamma_download';
  final m = mime.split(';').first.trim().toLowerCase();
  final ext = _mimeExt[m];
  if (ext != null && !RegExp(r'\.[A-Za-z0-9]{2,5}$').hasMatch(n)) n += ext;
  if (n.length > 120) {
    final dot = n.lastIndexOf('.');
    final tail = dot > 0 && n.length - dot <= 8 ? n.substring(dot) : '';
    n = n.substring(0, 120 - tail.length) + tail;
  }
  return n;
}

/// The mime type and bytes inside a `data:` link, or null when it is not one (or is damaged).
({String mime, Uint8List bytes})? parseDataUrl(String url) {
  if (!url.toLowerCase().startsWith('data:')) return null;
  final comma = url.indexOf(',');
  if (comma < 0) return null;
  final head = url.substring(5, comma);
  final body = url.substring(comma + 1);
  final parts = head.split(';');
  final mime = parts.first.trim().isEmpty ? 'text/plain' : parts.first.trim().toLowerCase();
  try {
    final bytes = parts.skip(1).any((p) => p.trim().toLowerCase() == 'base64')
        ? base64.decode(base64.normalize(body.replaceAll(RegExp(r'\s'), '')))
        : Uint8List.fromList(utf8.encode(Uri.decodeComponent(body)));
    return (mime: mime, bytes: bytes);
  } catch (_) {
    return null;
  }
}

/// Runs in the page before it loads: remembers the `download=` file name of a link that is about to be clicked (also a link
/// that is clicked by code without being on the page, like the thumbnail button does), because Android's download callback
/// loses that name for `data:` links. It changes nothing that is drawn.
const dhammaPageScript = r'''
(function () {
  try {
    var remember = function (a) {
      try { if (a && a.hasAttribute && a.hasAttribute('download')) window.__dfDownloadName = a.getAttribute('download') || ''; } catch (e) {}
    };
    var orig = HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click = function () { remember(this); return orig.apply(this, arguments); };
    document.addEventListener('click', function (e) {
      var t = e.target;
      while (t && t !== document) { if (t.tagName === 'A') { remember(t); break; } t = t.parentNode; }
    }, true);
  } catch (e) {}
})();
''';

/// Reads the reply of the DramaFlow backend's `GET /dhamma/url` (`{"url": "https://….trycloudflare.com"}`): the address of
/// the Dhamma Studio Hub that runs next to it. Null when the reply is damaged, empty ("not running"), or not a free
/// Cloudflare tunnel address (only the person's own tunnel is ever taken over from a reply).
String? parseDhammaUrlReply(String body) {
  try {
    final m = jsonDecode(body);
    final raw = m is Map ? m['url'] : null;
    if (raw is! String || raw.trim().isEmpty) return null;
    final u = normalizeServerUrl(raw);
    if (u == null || !isTunnelUrl(u)) return null;
    return u;
  } catch (_) {
    return null;
  }
}
