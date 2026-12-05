import '../core/backend_link.dart';
import 'handoff_repo.dart';
import 'news_video_repo.dart';
import 'recap_backend_repo.dart';

/// The one Colab address, kept where each module already looks for its own: the Recap slot, the News Video slot (keeps its
/// other settings), and the Shorts and Dhamma addresses. On this phone only, not in a backup.
class BackendLinkRepo {
  static const _projectId = -1;
  static const shortsKind = 'shorts_server_url';
  static const dhammaKind = 'dhamma_url';
  final _docs = HandoffRepo();

  /// The saved Recap address and token, or null when none.
  Future<BackendLink?> load() async {
    final s = await RecapBackendRepo().load();
    if (!s.ready) return null;
    return BackendLink(base: s.url, token: s.token);
  }

  Future<void> save(BackendLink l) async {
    final recap = RecapBackendRepo();
    await recap.save((await recap.load()).copyWith(url: l.recapUrl, token: l.token));
    final news = NewsVideoRepo();
    await news.save((await news.load()).copyWith(url: l.newsUrl, token: l.token));
    await _docs.setDoc(_projectId, shortsKind, l.shortsUrl);
    await _docs.setDoc(_projectId, dhammaKind, l.dhammaUrl);
  }
}
