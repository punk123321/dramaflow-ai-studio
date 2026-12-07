import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/stage.dart';
import '../core/theme.dart';
import '../data/project.dart';
import '../state/project_store.dart';
import 'dhamma_hub_screen.dart';
import 'dhamma_offline_screen.dart';
import 'shorts_studio_screen.dart';
import 'recap_to_recap_screen.dart';
import 'original_recap_studio_screen.dart';
import 'dialogs.dart';
import 'fair_use_screen.dart';
import 'subtitle_studio_screen.dart';
import 'backup_screen.dart';
import 'news_screen.dart';
import 'news_video_screen.dart';
import 'nursery_screen.dart';
import 'scene_recap_screen.dart';
import 'stage_screen.dart';
import 'video_recap_screen.dart';
import 'publish_screen.dart';
import 'transformative_editor_screen.dart';
import 'recap_queue_screen.dart';
import 'studio_screen.dart';
import 'widgets.dart';

enum _Action { none, newsVideo, stage, workflow, library, studio, fairUse, transformative, publish, backup, videoRecap, sceneRecap, news, recapQueue, mediaStudio, nursery, dhamma, dhammaOffline, shorts, recapToRecap, originalRecap }

class _Module {
  const _Module(this.code, this.title, this.sub, this.color, this.phase, [this.action = _Action.none]);
  final String code;
  final String title;
  final String sub;
  final Color color;
  final int phase;
  final _Action action;
}

const _modules = <_Module>[
  _Module('VI', 'Video Index', 'အပိုင်းခွဲ', Color(0xFFFF9F43), 2, _Action.stage),
  _Module('GM', 'Recap Studio', 'Recap စာသား ရေးဖို့ ပြင်ဆင်', Color(0xFF3DDC84), 3, _Action.stage),
  _Module('ST', 'Subtitle Studio', 'SRT ပြင်၊ အမြန်၊ ခွဲ', Color(0xFF5B8CFF), 4, _Action.studio),
  _Module('TT', 'TTS / MP3', 'အသံ ထုတ်/ဖမ်း', Color(0xFF5B8CFF), 5, _Action.stage),
  _Module('ED', 'Video Editor', 'Preview · Effect · Timeline', Color(0xFFA46BFF), 6, _Action.transformative),
  _Module('RN', 'Render Center', 'MP4 ထုတ်', Color(0xFFF2C94C), 7, _Action.stage),
  _Module('DL', 'Drama Library', 'ဇာတ်လမ်း၊ အပိုင်း', Color(0xFFFF9F43), 2, _Action.library),
  _Module('FU', 'Copyright & Fair Use', 'Upload မတင်ခင် စစ်', Color(0xFFF2C94C), 8, _Action.fairUse),
  _Module('VR', 'Video Recap', 'ဗီဒီယိုကြည့်ပြီး script ရေး', Color(0xFFB36BFF), 13, _Action.videoRecap),
  _Module('SR', 'Scene Studio', 'Scene ခွဲ + ပုံစာရွက်', Color(0xFFFF7A59), 14, _Action.sceneRecap),
  _Module('RQ', 'Recap Queue', 'Episode များ တန်းစီ', Color(0xFFB36BFF), 15, _Action.recapQueue),
  _Module('RR', 'Recap to Recap', 'Video → commentary recap MP4', Color(0xFFFF3B5C), 20, _Action.recapToRecap),
  _Module('OR', 'Original Recap Studio', 'Video / စာတန်း → ဇာတ်လမ်းပြော recap', Color(0xFF7B61FF), 21, _Action.originalRecap),
  _Module('MS', 'Creator Studio', 'Download · ဖြတ် · စာတန်း · YouTube', Color(0xFF34D399), 16, _Action.mediaStudio),
  _Module('NS', 'Nursery Song', 'ကလေးသီချင်း video', Color(0xFFFF8FC8), 17, _Action.nursery),
  _Module('DH', 'Dhamma Studio Hub', 'ဓမ္မ video ပြုလုပ်ရန်', Color(0xFFD99329), 18, _Action.dhamma),
  _Module('DO', 'Dhamma Studio', 'ဓမ္မ video ထုတ်ရန် · ဖုန်းပေါ်မှာပဲ ရ', Color(0xFFFFC857), 18, _Action.dhammaOffline),
  _Module('SS', 'Shorts Studio', 'Link → 9:16 Short · AI Highlight', Color(0xFFFF3B5C), 19, _Action.shorts),
  _Module('NV', 'News Video', 'သတင်း → ဗီဒီယို', Color(0xFF22D3EE), 15, _Action.newsVideo),
  _Module('NW', 'သတင်း (RSS)', 'သတင်းဖတ်၊ script ရေး', Color(0xFF2FA8FF), 14, _Action.news),
  _Module('BK', 'Backup / Restore', 'Project သိမ်း/ပြန်ယူ', Color(0xFF8E9AAF), 12, _Action.backup),
  _Module('UP', 'Upload & Thumbnail', 'ခေါင်းစဉ်၊ hashtag၊ ပုံ', Color(0xFFFF6B9D), 11, _Action.publish),
];


/// One of the four category cards on Home. Tapping it opens a sheet with [codes] (module codes), except a card that has
/// [direct] set: that one opens its module at once.
class _Hub {
  const _Hub({required this.key, required this.title, required this.sub, required this.icon, required this.color, this.codes = const [], this.direct});
  final String key;
  final String title;
  final String sub;
  final IconData icon;
  final Color color;
  final List<String> codes;
  final String? direct;
}

const _hubs = <_Hub>[
  _Hub(
    key: 'hubRecap',
    title: 'Recap',
    sub: 'Recap · Video · Queue',
    icon: Icons.auto_awesome_rounded,
    color: Color(0xFF8B5CF6),
    codes: ['GM', 'VR', 'RQ', 'RR', 'OR'],
  ),
  _Hub(
    key: 'hubVoice',
    title: 'Voice',
    sub: 'TTS / MP3 · Dhamma',
    icon: Icons.mic_rounded,
    color: Color(0xFFEC4899),
    codes: ['TT', 'DO'],
  ),
  _Hub(
    key: 'hubSubtitle',
    title: 'Subtitle',
    sub: 'Subtitle Studio',
    icon: Icons.closed_caption_rounded,
    color: Color(0xFF22D3EE),
    direct: 'ST',
  ),
  _Hub(
    key: 'hubVideo',
    title: 'Video',
    sub: 'Index · Scene · Editor · Render',
    icon: Icons.movie_filter_rounded,
    color: Color(0xFFFF9F43),
    codes: ['VI', 'SR', 'ED', 'RN'],
  ),
  _Hub(
    key: 'hubPublish',
    title: 'Publish',
    sub: 'Creator · Library · Fair Use · Upload',
    icon: Icons.cloud_upload_rounded,
    color: Color(0xFFFF6B9D),
    codes: ['MS', 'DL', 'FU', 'UP'],
  ),
];

/// The standalone channels and utilities under "Tools & Channels" (each appears once; none is inside a hub).
const _toolCodes = <String>['NS', 'NV', 'NW', 'BK', 'SS'];

IconData _iconFor(String code) => switch (code) {
      'GM' => Icons.auto_awesome_rounded,
      'VR' => Icons.smart_display_rounded,
      'RQ' => Icons.playlist_play_rounded,
      'RR' => Icons.movie_creation_rounded,
      'OR' => Icons.auto_stories_rounded,
      'DL' => Icons.video_library_rounded,
      'FU' => Icons.verified_user_rounded,
      'TT' => Icons.mic_rounded,
      'DH' => Icons.self_improvement_rounded,
      'DO' => Icons.phone_android_rounded,
      'ST' => Icons.closed_caption_rounded,
      'VI' => Icons.view_timeline_rounded,
      'SR' => Icons.grid_view_rounded,
      'ED' => Icons.movie_filter_rounded,
      'RN' => Icons.rocket_launch_rounded,
      'NS' => Icons.music_note_rounded,
      'NV' => Icons.movie_creation_rounded,
      'NW' => Icons.newspaper_rounded,
      'MS' => Icons.video_settings_rounded,
      'UP' => Icons.cloud_upload_rounded,
      'BK' => Icons.cloud_sync_rounded,
      'SS' => Icons.crop_portrait_rounded,
      _ => Icons.apps_rounded,
    };

Stage _stageFor(String code) => switch (code) {
      'VI' => Stage.videoIndex,
      'GM' => Stage.copy,
      'TT' => Stage.tts,
      _ => Stage.render,
    };

_Module _moduleFor(String code) => _modules.firstWhere((m) => m.code == code);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenWorkflow, required this.onOpenLibrary});

  final VoidCallback onOpenWorkflow;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ProjectStore>();
    final resume = store.resumeCandidate;
    final tools = [for (final c in _toolCodes) _moduleFor(c)];

    return DfScaffold(
      body: SafeArea(
        bottom: false,
        child: store.loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  Reveal(child: _Header(onBackup: () => _openModule(context, _moduleFor('BK'), onOpenWorkflow, onOpenLibrary))),
                  const SizedBox(height: 16),
                  if (store.error != null) ErrorBanner(store.error!),
                  Reveal(
                    index: 1,
                    child: resume != null
                        ? _ResumeCard(
                            project: resume,
                            onResume: () {
                              store.open(resume);
                              onOpenWorkflow();
                            },
                          )
                        : const _StartCard(),
                  ),
                  if (resume != null) ...[
                    const SizedBox(height: 10),
                    Reveal(index: 2, child: const _NewProjectRow()),
                  ],
                  const SectionTitle('Studio'),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _hubs.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 128,
                    ),
                    itemBuilder: (_, i) {
                      final h = _hubs[i];
                      return Reveal(
                        index: i + 2,
                        child: _StudioTile(
                          key: Key(h.key),
                          title: h.title,
                          sub: h.sub,
                          icon: h.icon,
                          color: h.color,
                          onTap: () => h.direct != null
                              ? _openModule(context, _moduleFor(h.direct!), onOpenWorkflow, onOpenLibrary)
                              : _openHubSheet(context, h, onOpenWorkflow, onOpenLibrary),
                        ),
                      );
                    },
                  ),
                  const SectionTitle('Tools & Channels'),
                  Reveal(
                    index: 6,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in tools)
                          _ToolChip(
                            title: m.title,
                            icon: _iconFor(m.code),
                            color: m.color,
                            onTap: () => _openModule(context, m, onOpenWorkflow, onOpenLibrary),
                          ),
                      ],
                    ),
                  ),
                  if (store.items.isNotEmpty) ...[
                    const SectionTitle('Project များ'),
                    for (final p in store.items) _ProjectTile(project: p, onOpenWorkflow: onOpenWorkflow),
                  ],
                ],
              ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBackup});

  final VoidCallback onBackup;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            gradient: DfGradients.aurora,
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
            boxShadow: [BoxShadow(color: DfColors.accent.withValues(alpha: 0.5), blurRadius: 18, offset: const Offset(0, 6))],
          ),
          child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => const LinearGradient(colors: [Colors.white, Color(0xFFC4B5FD), DfColors.cyan]).createShader(r),
                child: const Text('DramaFlow', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: Colors.white)),
              ),
              const Text('AI Studio · recap ဗီဒီယို ဖုန်းထဲမှာတင်', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: DfColors.muted)),
            ],
          ),
        ),
        Pressable(
          onTap: onBackup,
          radius: 14,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: DfGradients.glass,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: DfColors.glassEdge),
            ),
            child: const Icon(Icons.cloud_sync_rounded, color: Colors.white70, size: 22),
          ),
        ),
      ],
    );
  }
}

/// A big glass tile for one step of the studio.
class _StudioTile extends StatelessWidget {
  const _StudioTile({super.key, required this.title, required this.sub, required this.icon, required this.color, required this.onTap});

  final String title;
  final String sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: DfGradients.glass,
          color: DfColors.surface.withValues(alpha: 0.5),
          border: Border.all(color: DfColors.glassEdge),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 8))],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -34,
              top: -34,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [color.withValues(alpha: 0.38), color.withValues(alpha: 0)]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GlowChip(icon: icon, color: color, size: 42),
                    ],
                  ),
                  const Spacer(),
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: DfColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({required this.title, required this.icon, required this.color, required this.onTap});

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: DfGradients.glass,
          color: DfColors.surface.withValues(alpha: 0.4),
          border: Border.all(color: DfColors.glassEdge),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Shown when there is no project to continue.
class _StartCard extends StatelessWidget {
  const _StartCard();

  @override
  Widget build(BuildContext context) {
    final empty = context.select<ProjectStore, bool>((s) => s.items.isEmpty);
    return Glass(
      tint: DfColors.accent,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recap · Voice · Subtitle · Render', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            empty ? 'Project မရှိသေးပါဘူး။ ပထမဆုံး project ကို စလိုက်ပါ။' : 'Project တစ်ခု ရွေးပါ၊ ဒါမှမဟုတ် အသစ်စပါ။',
            style: const TextStyle(fontSize: 12.5, color: DfColors.muted),
          ),
          const SizedBox(height: 14),
          GradientButton(label: 'Project အသစ်', icon: Icons.add_rounded, onPressed: () => showNewProjectSheet(context)),
        ],
      ),
    );
  }
}

class _NewProjectRow extends StatelessWidget {
  const _NewProjectRow();

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => showNewProjectSheet(context),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: DfGradients.glass,
          border: Border.all(color: DfColors.accent.withValues(alpha: 0.5)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: DfColors.accent, size: 22),
            SizedBox(width: 6),
            Text('Project အသစ်', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.project, required this.onResume});

  final Project project;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final stage = project.currentStage;
    return Glass(
      tint: DfColors.accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Poster(title: project.dramaTitle, width: 58, height: 78),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                      child: const Text('ဆက်လုပ်ရန်', style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 6),
                    Text(project.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      '${project.dramaTitle} · အပိုင်း ${project.episode} · ${formatWhen(project.updatedAt)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: DfColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          StageBar(project: project),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: stage.color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: stage.color, blurRadius: 8)]),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('အဆင့် ${stage.index + 1} · ${stage.title}', style: const TextStyle(fontSize: 13))),
            ],
          ),
          const SizedBox(height: 12),
          GradientButton(label: 'ဆက်လုပ်မယ်', icon: Icons.play_arrow_rounded, onPressed: onResume),
        ],
      ),
    );
  }
}

/// The sheet of one category card. A row closes the sheet, then opens its module; the modules that need a project show the
/// "create a project first" message themselves (see [_openModule]), the others open straight away.
void _openHubSheet(BuildContext context, _Hub hub, VoidCallback onOpenWorkflow, VoidCallback onOpenLibrary) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DfColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              GlowChip(icon: hub.icon, color: hub.color, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(hub.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  Text(hub.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: DfColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final code in hub.codes)
                      _SheetRow(
                        module: _moduleFor(code),
                        icon: _iconFor(code),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _openModule(context, _moduleFor(code), onOpenWorkflow, onOpenLibrary);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.module, required this.icon, required this.onTap});

  final _Module module;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: onTap,
        radius: 16,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: DfGradients.glass,
            color: DfColors.raise.withValues(alpha: 0.5),
            border: Border.all(color: DfColors.glassEdge),
          ),
          child: Row(children: [
            GlowChip(icon: icon, color: module.color, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(module.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                Text(module.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: DfColors.muted)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white54),
          ]),
        ),
      ),
    );
  }
}

/// Opens one module. Used by the studio tiles, the tool chips and the header.
void _openModule(BuildContext context, _Module module, VoidCallback onOpenWorkflow, VoidCallback onOpenLibrary) {
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();

  void push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  if (module.action == _Action.library) {
    onOpenLibrary();
    return;
  }
  if (module.action == _Action.backup) {
    // Works without a project, so a fresh install can restore.
    push(const BackupScreen());
    return;
  }
  if (module.action == _Action.news) {
    push(const NewsScreen());
    return;
  }
  if (module.action == _Action.recapQueue) {
    // Picks its own episodes, so it needs no current project.
    push(const RecapQueueScreen());
    return;
  }
  if (module.action == _Action.mediaStudio) {
    // Needs no project: the files live on the user's own backend.
    push(const StudioScreen());
    return;
  }
  if (module.action == _Action.nursery) {
    // Needs no project: the song, pictures and prompts are kept on this phone; the video comes from the user's own backend.
    push(const NurseryScreen());
    return;
  }
  if (module.action == _Action.dhammaOffline) {
    // Needs no project and no internet: the picture and the video are made on this phone.
    push(const DhammaOfflineScreen());
    return;
  }
  if (module.action == _Action.recapToRecap) {
    // Needs no project: the YouTube link or a video on this phone becomes a new commentary recap, start to finish.
    push(const RecapToRecapScreen());
    return;
  }
  if (module.action == _Action.originalRecap) {
    // Needs no project: a long video (or its subtitles) becomes a story-style recap, online or fully on this phone.
    push(const OriginalRecapStudioScreen());
    return;
  }
  if (module.action == _Action.shorts) {
    // Needs no project: the link goes to the user's own Colab server, or a video on this phone is cut here.
    push(const ShortsStudioScreen());
    return;
  }
  if (module.action == _Action.dhamma) {
    // Needs no project: it is the user's own web app on their Colab, shown full screen.
    push(const DhammaHubScreen());
    return;
  }
  if (module.action == _Action.newsVideo) {
    // Needs no project: the video comes from the user's own backend.
    push(const NewsVideoScreen());
    return;
  }
  if (module.action == _Action.none) {
    messenger.showSnackBar(SnackBar(
      content: Text('${module.title} ကို Phase ${module.phase} မှာ ရေးမယ်။ အခု မရသေးပါဘူး။'),
    ));
    return;
  }
  final store = context.read<ProjectStore>();
  final target = store.current ?? store.resumeCandidate ?? (store.items.isNotEmpty ? store.items.first : null);
  if (target == null || target.id == null) {
    messenger.showSnackBar(const SnackBar(content: Text('Project တစ်ခု အရင်ဖန်တီးပါ။')));
    return;
  }
  switch (module.action) {
    case _Action.workflow:
      store.open(target);
      onOpenWorkflow();
    case _Action.stage:
      store.open(target);
      push(StageScreen(project: target, stage: _stageFor(module.code), title: module.title));
    case _Action.studio:
      push(SubtitleStudioScreen(project: target));
    case _Action.fairUse:
      push(FairUseScreen(project: target));
    case _Action.transformative:
      push(TransformativeEditorScreen(project: target));
    case _Action.sceneRecap:
      push(SceneRecapScreen(project: target));
    case _Action.videoRecap:
      push(VideoRecapScreen(project: target));
    case _Action.publish:
      push(PublishScreen(project: target));
    case _Action.library:
    case _Action.recapQueue:
    case _Action.mediaStudio:
    case _Action.news:
    case _Action.newsVideo:
    case _Action.nursery:
    case _Action.dhamma:
    case _Action.dhammaOffline:
    case _Action.shorts:
    case _Action.recapToRecap:
    case _Action.originalRecap:
    case _Action.backup:
    case _Action.none:
      break;
  }
}


class _ProjectTile extends StatelessWidget {
  const _ProjectTile({required this.project, required this.onOpenWorkflow});

  final Project project;
  final VoidCallback onOpenWorkflow;

  Future<void> _menu(BuildContext context, String action) async {
    final store = context.read<ProjectStore>();
    if (action == 'rename') {
      final name = await askText(context, 'နာမည်ပြောင်းမယ်', project.name);
      if (name != null) await store.rename(project, name);
    } else if (action == 'duplicate') {
      await store.duplicate(project);
    } else if (action == 'delete') {
      final ok = await confirmDelete(context, project.name);
      if (ok) await store.delete(project);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stage = project.currentStage;
    final label = project.finished ? 'ပြီး' : stage.title;
    final color = project.finished ? DfColors.ok : stage.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: () {
          context.read<ProjectStore>().open(project);
          onOpenWorkflow();
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: DfGradients.glass,
            color: DfColors.surface.withValues(alpha: 0.45),
            border: Border.all(color: DfColors.glassEdge),
          ),
          child: Row(
            children: [
              Poster(title: project.dramaTitle, width: 44, height: 58),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      '${project.dramaTitle} · EP ${project.episode} · ${formatWhen(project.updatedAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: DfColors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    StageBar(project: project),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: color.withValues(alpha: 0.5)),
                ),
                child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              PopupMenuButton<String>(
                onSelected: (a) => _menu(context, a),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('နာမည်ပြောင်း')),
                  PopupMenuItem(value: 'duplicate', child: Text('ကူးယူ')),
                  PopupMenuItem(value: 'delete', child: Text('ဖျက်')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
