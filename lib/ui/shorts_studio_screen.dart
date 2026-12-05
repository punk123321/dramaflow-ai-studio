import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../core/shorts.dart';
import '../data/handoff_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/local_shorts_service.dart';
import '../platform/render_channel.dart';
import '../platform/shorts_api_service.dart';
import '../platform/video_import.dart';

class ShortsStudioScreen extends StatefulWidget {
  const ShortsStudioScreen({super.key});

  @override
  State<ShortsStudioScreen> createState() => _ShortsStudioScreenState();
}

class _ShortsStudioScreenState extends State<ShortsStudioScreen> {
  static const _pid = -1;
  static const _urlKind = 'shorts_server_url';
  final _docs = HandoffRepo();
  final _apiService = ShortsApiService();
  final _localService = LocalShortsService();

  final _urlController = TextEditingController();
  final _startController = TextEditingController(text: '10');
  final _serverUrlController = TextEditingController();

  bool _useCloudAI = true;
  bool _isServerOnline = false;
  bool _isCheckingServer = false;

  // Target Platform for SEO & Hashtags
  String _targetPlatform = 'youtube'; // youtube | reels | tiktok

  // Video Preview
  VideoMetaInfo? _videoMeta;
  bool _isFetchingMeta = false;

  // AI Auto-Highlight Finder
  bool _isFindingHighlights = false;
  int _preRollSeconds = 15; // 15s for Sports/Goals, 5s for Talk/Podcast
  List<HighlightClip> _highlights = [];
  int? _selectedHighlightRank;

  // Clip & Render Settings
  int _selectedDuration = 30;
  String _selectedFraming = 'action_track'; // action_track | face_track | blur_bg
  String _selectedLang = 'en_to_my';        // en_to_my | my | en
  bool _burnSubtitles = true;

  // Processing & Output State
  bool _isProcessing = false;
  String _statusText = '';
  double _progress = 0.0;
  String? _completedVideoPath;
  ViralSeoPack? _seoPack;
  String? _errorMessage;

  // In-App 9:16 Video Player
  VideoPlayerController? _videoController;
  bool _isMuted = false;

  static const _bgDark = Color(0xFF0D0F14);
  static const _cardDark = Color(0xFF171A23);
  static const _borderDark = Color(0xFF262B38);
  static const _accentPink = Color(0xFFFF3B5C);
  static const _accentPurple = Color(0xFF7B61FF);

  @override
  void initState() {
    super.initState();
    _loadSavedServerUrl();
  }

  @override
  void dispose() {
    _disposeVideoPlayer();
    _urlController.dispose();
    _startController.dispose();
    _serverUrlController.dispose();
    _localService.dispose();
    super.dispose();
  }

  Future<void> _disposeVideoPlayer() async {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      await old.pause();
      await old.dispose();
    }
  }

  Future<void> _initVideoPreview(String filePath) async {
    await _disposeVideoPlayer();
    final controller = VideoPlayerController.file(File(filePath));
    await controller.initialize();
    await controller.setLooping(true);
    await controller.setVolume(_isMuted ? 0.0 : 1.0);
    await controller.play();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _videoController = controller);
  }

  Future<void> _loadSavedServerUrl() async {
    String savedUrl = '';
    try {
      savedUrl = await _docs.getDoc(_pid, _urlKind) ?? '';
    } catch (_) {}
    if (!mounted) return;
    _serverUrlController.text = savedUrl;
    if (savedUrl.isNotEmpty) {
      _verifyServer(savedUrl);
    }
  }

  Future<void> _verifyServer(String url) async {
    setState(() => _isCheckingServer = true);
    final online = await _apiService.checkHealth(url);
    if (!mounted) return;
    setState(() {
      _isServerOnline = online;
      _isCheckingServer = false;
    });
  }

  Future<void> _pasteAndFetchLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      _urlController.text = data.text!.trim();
      _fetchPreview();
    }
  }

  Future<void> _fetchPreview() async {
    final url = _urlController.text.trim();
    if (!url.contains('youtube.com') && !url.contains('youtu.be')) {
      setState(() => _videoMeta = null);
      return;
    }

    setState(() {
      _isFetchingMeta = true;
      _videoMeta = null;
    });

    final meta = await _localService.fetchVideoInfo(url);
    if (!mounted) return;
    setState(() {
      _videoMeta = meta;
      _isFetchingMeta = false;
    });
  }

  Future<void> _findAiHighlights() async {
    final url = _urlController.text.trim();
    final baseUrl = _serverUrlController.text.trim();
    if (url.isEmpty) {
      _showSnack('Video Link အရင်ထည့်ပေးပါ။', isError: true);
      return;
    }
    if (baseUrl.isEmpty) {
      _openServerSettingsSheet();
      _showSnack('Colab Server URL အရင်ထည့်ပေးပါ။', isError: true);
      return;
    }

    setState(() {
      _isFindingHighlights = true;
      _highlights = [];
      _selectedHighlightRank = null;
      _errorMessage = null;
    });

    try {
      final clips = await _apiService.findHighlights(
        baseUrl: baseUrl,
        videoUrl: url,
        clipDuration: _selectedDuration,
        preRoll: _preRollSeconds,
      );
      if (!mounted) return;
      setState(() {
        _highlights = clips;
        _isFindingHighlights = false;
      });
      if (clips.isNotEmpty) {
        _selectHighlight(clips.first);
        _showSnack('Viral Highlight ${clips.length} ခု ရှာတွေ့ပါပြီ!');
      } else {
        _showSnack('Highlight မတွေ့ပါ။ Start Time ကိုယ်တိုင်ထည့်နိုင်ပါသည်။', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isFindingHighlights = false);
      _showSnack('Highlights ရှာမရပါ: $e', isError: true);
    }
  }

  void _selectHighlight(HighlightClip clip) {
    setState(() {
      _selectedHighlightRank = clip.rank;
      _startController.text = clip.startTime.toString();
      _selectedDuration = clip.duration;
    });
  }

  void _onPlatformChanged(String platform) {
    setState(() {
      _targetPlatform = platform;
      if (_completedVideoPath != null) {
        _seoPack = _localService.generateViralSeo(_videoMeta, _selectedLang, platform);
      }
    });
  }

  Future<void> _generateShort() async {
    if (_isProcessing) return;
    final url = _urlController.text.trim();
    if (_useCloudAI && url.isEmpty) {
      _showSnack('Video Link အရင်ထည့်ပေးပါ။', isError: true);
      return;
    }

    await _disposeVideoPlayer();
    final startTime = int.tryParse(_startController.text.trim()) ?? 0;

    setState(() {
      _isProcessing = true;
      _completedVideoPath = null;
      _seoPack = null;
      _errorMessage = null;
      _progress = 0.05;
      _statusText = 'Initializing...';
    });

    try {
      String outPath;
      if (_useCloudAI) {
        outPath = await _runCloudPipeline(url, startTime);
      } else {
        outPath = await _runLocalPipeline(url, startTime);
      }

      if (!mounted) return;
      final seo = _localService.generateViralSeo(_videoMeta, _selectedLang, _targetPlatform);
      setState(() {
        _completedVideoPath = outPath;
        _seoPack = seo;
        _statusText = 'Ready to Preview & Save!';
        _progress = 1.0;
        _isProcessing = false;
      });

      await _initVideoPreview(outPath);
      _showSnack('Short ဗီဒီယို ဖန်တီးပြီးပါပြီ!');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isProcessing = false;
      });
    }
  }

  Future<String> _runCloudPipeline(String url, int startTime) async {
    final baseUrl = _serverUrlController.text.trim();
    if (baseUrl.isEmpty) {
      _openServerSettingsSheet();
      throw Exception('Colab Server URL မထည့်ရသေးပါ။');
    }

    setState(() {
      _statusText = 'Sending job to Colab GPU...';
      _progress = 0.1;
    });

    final jobId = await _apiService.startCloudJob(
      baseUrl: baseUrl,
      videoUrl: url,
      startTime: startTime,
      duration: _selectedDuration,
      language: _selectedLang,
      framing: _selectedFraming,
      burnSubtitles: _burnSubtitles,
    );

    final deadline = DateTime.now().add(const Duration(minutes: 40));
    var failedPolls = 0;
    while (mounted) {
      if (DateTime.now().isAfter(deadline)) throw Exception('Colab က ၄၀ မိနစ်ကျော် မပြီးသေးလို့ ရပ်လိုက်ပါပြီ။');
      await Future.delayed(const Duration(seconds: 2));
      Map<String, dynamic> statusData;
      try {
        statusData = await _apiService.getJobStatus(baseUrl, jobId);
        failedPolls = 0;
      } catch (_) {
        // A tunnel can blink; give up only after several misses in a row.
        if (++failedPolls >= 8) rethrow;
        continue;
      }
      final st = statusData['status'] as String? ?? 'unknown';

      if (st == 'downloading') {
        setState(() {
          _statusText = 'Fast-downloading clip on Colab...';
          _progress = 0.25;
        });
      } else if (st == 'transcribing') {
        setState(() {
          _statusText = 'AI Whisper generating subtitles...';
          _progress = 0.50;
        });
      } else if (st == 'rendering') {
        setState(() {
          _statusText = _selectedFraming == 'action_track'
              ? 'AI Action Tracking & Rendering 9:16...'
              : 'Rendering 9:16 on Colab...';
          _progress = 0.72;
        });
      } else if (st == 'completed') {
        setState(() {
          _statusText = 'Downloading final video to phone...';
          _progress = 0.85;
        });

        final dir = await getTemporaryDirectory();
        final outPath = '${dir.path}/short_$jobId.mp4';

        await _apiService.downloadVideo(
          baseUrl: baseUrl,
          jobId: jobId,
          savePath: outPath,
          onProgress: (dlProg) {
            if (!mounted) return;
            setState(() => _progress = 0.85 + (dlProg * 0.15));
          },
        );
        return outPath;
      } else if (st == 'failed') {
        throw Exception(statusData['error'] ?? 'Cloud rendering failed');
      }
    }
    throw Exception('Cancelled');
  }

  Future<String> _runLocalPipeline(String url, int startTime) async {
    // Quick Local works on a video that is already on the phone (the app never downloads from YouTube by itself).
    setState(() {
      _statusText = 'ဖုန်းထဲက ဗီဒီယို ရွေးပါ...';
      _progress = 0.05;
    });
    final video = await VideoImport.pick();
    if (video == null) throw Exception('ဗီဒီယို မရွေးဘဲ ပယ်ဖျက်လိုက်ပါပြီ');
    final aspect = video.width > 0 && video.height > 0 ? video.width / video.height : 16 / 9;
    return _localService.processLocalShort(
      videoUri: video.uri,
      aspect: aspect,
      sourceMs: video.durationMs,
      startTime: startTime,
      duration: _selectedDuration,
      framing: _selectedFraming == 'blur_bg' ? 'blur_bg' : 'center_crop',
      onStatus: (stage, prog) {
        if (!mounted) return;
        setState(() {
          _statusText = stage;
          _progress = prog;
        });
      },
    );
  }

  Future<void> _saveToGallery() async {
    if (_completedVideoPath == null) return;
    try {
      final path = _completedVideoPath!;
      final base = path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
      try {
        await RenderChannel.saveToGallery(path, base);
      } on PlatformException catch (e) {
        if (e.code != 'use_export') rethrow;
        await AudioChannel.export(path, '$base.mp4', 'video/mp4');
      }
      _showSnack('Gallery ထဲသို့ အောင်မြင်စွာ သိမ်းပြီးပါပြီ!');
    } catch (e) {
      _showSnack('Gallery သိမ်းရာတွင် Error တက်ပါသည်: $e', isError: true);
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    _showSnack('$label ကို Copy ကူးပြီးပါပြီ!');
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? Colors.redAccent : const Color(0xFF1E8E3E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _openServerSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Colab AI Server Settings',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Colab မှ ထွက်လာသော Cloudflare URL ကို ထည့်ပါ။',
              style: TextStyle(color: Colors.grey[400], fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _serverUrlController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'https://xxxx.trycloudflare.com',
                hintStyle: TextStyle(color: Colors.grey[600]),
                filled: true,
                fillColor: _bgDark,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _borderDark),
                ),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.paste, color: _accentPurple),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    if (d?.text != null) _serverUrlController.text = d!.text!.trim();
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Save & Test Connection', style: TextStyle(fontWeight: FontWeight.w600)),
                onPressed: () async {
                  final url = cleanServerUrl(_serverUrlController.text);
                  _serverUrlController.text = url;
                  try {
                    await _docs.setDoc(_pid, _urlKind, url);
                  } catch (_) {}
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _verifyServer(url);
                  _showSnack(
                    _isServerOnline ? 'Colab Server ချိတ်ဆက်မှု အောင်မြင်ပါတယ်!' : 'Server ချိတ်မရပါ (URL ပြန်စစ်ပါ)',
                    isError: !_isServerOnline,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      appBar: AppBar(
        backgroundColor: _bgDark,
        elevation: 0,
        title: const Row(
          children: [
            Icon(Icons.bolt_rounded, color: _accentPink, size: 26),
            SizedBox(width: 6),
            Text(
              'Shorts Studio',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
        actions: [
          GestureDetector(
            onTap: _openServerSettingsSheet,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _cardDark,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _isServerOnline ? Colors.greenAccent.withAlpha(128) : _borderDark,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isCheckingServer
                          ? Colors.amber
                          : (_isServerOnline ? Colors.greenAccent : Colors.redAccent),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isServerOnline ? 'GPU Online' : 'Setup GPU',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildModeToggle(),
            const SizedBox(height: 14),
            _buildPlatformSelector(),
            const SizedBox(height: 14),
            _buildLinkInputCard(),
            if (_isFetchingMeta)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(color: _accentPurple, backgroundColor: _cardDark),
              ),
            if (_videoMeta != null) _buildVideoPreviewCard(_videoMeta!),
            if (_useCloudAI) ...[
              const SizedBox(height: 16),
              _buildAiHighlightsSection(),
            ],
            const SizedBox(height: 18),
            _buildSectionTitle('Clip Timing'),
            const SizedBox(height: 10),
            _buildTimingCard(),
            const SizedBox(height: 18),
            _buildSectionTitle('9:16 Framing Style'),
            const SizedBox(height: 10),
            _buildFramingSelector(),
            const SizedBox(height: 18),
            if (_useCloudAI) ...[
              _buildSectionTitle('AI Subtitles (MM / EN)'),
              const SizedBox(height: 10),
              _buildSubtitleCard(),
              const SizedBox(height: 20),
            ],
            if (_errorMessage != null) _buildErrorCard(_errorMessage!),
            if (_isProcessing) _buildProgressCard(),
            if (_completedVideoPath != null) ...[
              _buildCompletedPlayerSection(),
              if (_seoPack != null) _buildViralSeoCard(_seoPack!),
            ],
            const SizedBox(height: 14),
            _buildGenerateButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(color: Colors.grey[300], fontSize: 14, fontWeight: FontWeight.w600),
    );
  }

  Widget _buildModeToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderDark),
      ),
      child: Row(
        children: [
          Expanded(
            child: _modeTab(
              label: 'Pro Colab AI',
              subtitle: 'AI Highlights + Track',
              icon: Icons.auto_awesome,
              isSelected: _useCloudAI,
              onTap: () => setState(() => _useCloudAI = true),
            ),
          ),
          Expanded(
            child: _modeTab(
              label: 'Quick Local',
              subtitle: 'On-Device FFmpeg',
              icon: Icons.smartphone_rounded,
              isSelected: !_useCloudAI,
              onTap: () => setState(() => _useCloudAI = false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTab({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: _isProcessing ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          gradient: isSelected ? const LinearGradient(colors: [_accentPurple, _accentPink]) : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? Colors.white : Colors.grey[500], size: 18),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.grey[400],
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: isSelected ? Colors.white70 : Colors.grey[600],
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlatformSelector() {
    final platforms = {
      'youtube': ('YouTube Shorts', Icons.play_circle_fill_rounded),
      'reels': ('FB Reels', Icons.movie_filter_rounded),
      'tiktok': ('TikTok', Icons.music_note_rounded),
    };
    return Row(
      children: platforms.entries.map((e) {
        final active = _targetPlatform == e.key;
        return Expanded(
          child: GestureDetector(
            onTap: () => _onPlatformChanged(e.key),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: active ? _accentPink.withAlpha(41) : _cardDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: active ? _accentPink : _borderDark),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(e.value.$2, size: 14, color: active ? _accentPink : Colors.grey[500]),
                  const SizedBox(width: 5),
                  Text(
                    e.value.$1,
                    style: TextStyle(
                      color: active ? Colors.white : Colors.grey[400],
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLinkInputCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderDark),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_rounded, color: _accentPink),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _urlController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              onSubmitted: (_) => _fetchPreview(),
              decoration: InputDecoration(
                hintText: _useCloudAI
                    ? 'Paste YouTube, FB Reels or TikTok link...'
                    : 'YouTube link (title/SEO အတွက်၊ မထည့်လည်းရ) — ဗီဒီယိုကို ဖုန်းထဲက ရွေးမယ်',
                hintStyle: TextStyle(color: Colors.grey[600], fontSize: 13),
                border: InputBorder.none,
              ),
            ),
          ),
          TextButton(
            onPressed: _pasteAndFetchLink,
            style: TextButton.styleFrom(
              backgroundColor: _accentPurple.withAlpha(38),
              foregroundColor: _accentPurple,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Paste', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPreviewCard(VideoMetaInfo meta) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderDark),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(meta.thumbnailUrl, width: 96, height: 56, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  meta.durationSeconds > 0 ? '${meta.author} • ${meta.durationSeconds ~/ 60}:${(meta.durationSeconds % 60).toString().padLeft(2, '0')}' : meta.author,
                  style: TextStyle(color: Colors.grey[400], fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiHighlightsSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accentPurple.withAlpha(89)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_fix_high_rounded, color: _accentPurple, size: 18),
              const SizedBox(width: 6),
              const Text(
                'AI Auto-Highlight Finder',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const Spacer(),
              // Pre-roll toggle: Sports (15s) vs Talk (5s)
              GestureDetector(
                onTap: () => setState(() => _preRollSeconds = _preRollSeconds == 15 ? 5 : 15),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _bgDark,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _borderDark),
                  ),
                  child: Text(
                    _preRollSeconds == 15 ? '⚽ Sports (-15s)' : '🎙️ Talk (-5s)',
                    style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isFindingHighlights || _isProcessing ? null : _findAiHighlights,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: _accentPurple.withAlpha(36),
                side: BorderSide(color: _accentPurple.withAlpha(153)),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: _isFindingHighlights
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _accentPurple),
                    )
                  : const Icon(Icons.bolt_rounded, color: _accentPurple, size: 18),
              label: Text(
                _isFindingHighlights ? 'Scanning Viral Moments...' : 'Find Best Viral Highlights',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
          if (_highlights.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _highlights.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final clip = _highlights[i];
                  final isSelected = _selectedHighlightRank == clip.rank;
                  return GestureDetector(
                    onTap: () => _selectHighlight(clip),
                    child: Container(
                      width: 162,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isSelected ? _accentPink.withAlpha(41) : _bgDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? _accentPink : _borderDark,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Clip #${clip.rank}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _accentPink.withAlpha(51),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '🔥 ${clip.viralScore}%',
                                  style: const TextStyle(color: _accentPink, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            clip.label,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          Text(
                            clip.reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.grey[400], fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimingCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Start At (sec):', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(width: 12),
              SizedBox(
                width: 90,
                height: 38,
                child: TextField(
                  controller: _startController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    contentPadding: EdgeInsets.zero,
                    filled: true,
                    fillColor: _bgDark,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _borderDark),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Text('Duration: ${_selectedDuration}s', style: const TextStyle(color: _accentPink, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [15, 30, 45, 60].map((sec) {
              final active = _selectedDuration == sec;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedDuration = sec),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: active ? _accentPink : _bgDark,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: active ? _accentPink : _borderDark),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${sec}s',
                      style: TextStyle(
                        color: active ? Colors.white : Colors.grey[400],
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFramingSelector() {
    if (!_useCloudAI) {
      return Row(
        children: [
          Expanded(
            child: _optionCard(
              title: 'Center Crop',
              subtitle: 'Full Screen 9:16',
              icon: Icons.crop_portrait_rounded,
              selected: _selectedFraming != 'blur_bg',
              onTap: () => setState(() => _selectedFraming = 'face_track'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _optionCard(
              title: 'Blur BG',
              subtitle: 'Keep Full Width',
              icon: Icons.blur_on_rounded,
              selected: _selectedFraming == 'blur_bg',
              onTap: () => setState(() => _selectedFraming = 'blur_bg'),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: _optionCard(
            title: 'Action Track',
            subtitle: 'Sports / Ball',
            icon: Icons.sports_soccer_rounded,
            selected: _selectedFraming == 'action_track',
            onTap: () => setState(() => _selectedFraming = 'action_track'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _optionCard(
            title: 'Face Track',
            subtitle: 'Podcast / Talk',
            icon: Icons.face_retouching_natural,
            selected: _selectedFraming == 'face_track',
            onTap: () => setState(() => _selectedFraming = 'face_track'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _optionCard(
            title: 'Blur BG',
            subtitle: 'Full Pitch',
            icon: Icons.blur_on_rounded,
            selected: _selectedFraming == 'blur_bg',
            onTap: () => setState(() => _selectedFraming = 'blur_bg'),
          ),
        ),
      ],
    );
  }

  Widget _optionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? _accentPurple.withAlpha(38) : _cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? _accentPurple : _borderDark, width: selected ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: selected ? _accentPurple : Colors.grey[500], size: 20),
            const SizedBox(height: 6),
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
            Text(subtitle, style: TextStyle(color: Colors.grey[400], fontSize: 10)),
          ],
        ),
      ),
    );
  }

  Widget _buildSubtitleCard() {
    final langs = {'en_to_my': 'EN → MM', 'my': 'Burmese', 'en': 'English'};

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderDark),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.subtitles_rounded, color: _accentPurple, size: 20),
                  SizedBox(width: 8),
                  Text('Auto Burn Subtitles', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ],
              ),
              Switch(
                value: _burnSubtitles,
                activeColor: _accentPink,
                onChanged: (v) => setState(() => _burnSubtitles = v),
              ),
            ],
          ),
          if (_burnSubtitles) ...[
            const SizedBox(height: 10),
            Row(
              children: langs.entries.map((e) {
                final active = _selectedLang == e.key;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedLang = e.key),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: active ? _accentPurple : _bgDark,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: active ? _accentPurple : _borderDark),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        e.value,
                        style: TextStyle(
                          color: active ? Colors.white : Colors.grey[400],
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accentPurple.withAlpha(128)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(_statusText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
              Text('${(_progress * 100).toInt()}%', style: const TextStyle(color: _accentPink, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              color: _accentPink,
              backgroundColor: _bgDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletedPlayerSection() {
    final vc = _videoController;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF13261B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.greenAccent.withAlpha(102)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 24),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Short Ready • 1080x1920 MP4',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _saveToGallery,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.greenAccent,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.download_done_rounded, size: 16),
                label: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
          if (vc != null && vc.value.isInitialized) ...[
            const SizedBox(height: 12),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 340,
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        VideoPlayer(vc),
                        Positioned.fill(
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                vc.value.isPlaying ? vc.pause() : vc.play();
                              });
                            },
                            child: Container(
                              color: Colors.transparent,
                              alignment: Alignment.center,
                              child: vc.value.isPlaying
                                  ? const SizedBox.shrink()
                                  : Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: const BoxDecoration(
                                        color: Colors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                                    ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _isMuted = !_isMuted;
                                vc.setVolume(_isMuted ? 0.0 : 1.0);
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                              child: Icon(
                                _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildViralSeoCard(ViralSeoPack seo) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department_rounded, color: _accentPink, size: 20),
              const SizedBox(width: 6),
              const Text(
                'Viral Title & Hashtags',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _copyText('${seo.viralTitle}\n\n${seo.hashtags}', 'Title & Hashtags'),
                icon: const Icon(Icons.copy_all_rounded, size: 16),
                label: const Text('Copy All', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                style: TextButton.styleFrom(foregroundColor: _accentPurple),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _seoRow('Title', seo.viralTitle),
          const SizedBox(height: 8),
          _seoRow('Tags', seo.hashtags),
        ],
      ),
    );
  }

  Widget _seoRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _bgDark,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _borderDark),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: Colors.grey[500], fontSize: 10, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 18),
            onPressed: () => _copyText(value, label),
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.only(left: 8),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String msg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.redAccent.withAlpha(31),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.redAccent.withAlpha(128)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
        ],
      ),
    );
  }

  Widget _buildGenerateButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _isProcessing
                ? [Colors.grey.shade800, Colors.grey.shade700]
                : const [_accentPurple, _accentPink],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: _isProcessing
              ? []
              : [
                  BoxShadow(
                    color: _accentPink.withAlpha(89),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: ElevatedButton.icon(
          onPressed: _isProcessing ? null : _generateShort,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          icon: _isProcessing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                )
              : const Icon(Icons.movie_creation_rounded, color: Colors.white),
          label: Text(
            _isProcessing
                ? 'Processing...'
                : (_useCloudAI ? 'Generate AI Short (Colab)' : 'Generate Quick Short (Local)'),
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
