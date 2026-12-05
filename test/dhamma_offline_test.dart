import 'package:aistudio/core/dhamma_offline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shapes keep 720 px on the shorter side', () {
    for (final s in DhammaShape.values) {
      expect(s.shortSide, 720);
      expect(s.width.isEven && s.height.isEven, true);
    }
    expect(DhammaShape.tall.aspect, lessThan(1));
    expect(DhammaShape.wide.aspect, greaterThan(1));
  });

  test('title from a file name', () {
    expect(dhammaTitleFromFile('မေတ္တာတရား_part-1.mp3'), 'မေတ္တာတရား part 1');
    expect(dhammaTitleFromFile('sermon.final.m4a'), 'sermon.final');
    expect(dhammaTitleFromFile('noext'), 'noext');
  });

  test('file name is safe and never empty', () {
    final t = DateTime(2026, 12, 3, 9, 5);
    expect(dhammaFileName('Metta Sutta / Talk #1', t), 'dhamma_Metta_Sutta_Talk_1_20261203_0905');
    expect(dhammaFileName('မေတ္တာတရား', t), 'dhamma_sermon_20261203_0905');
    expect(dhammaFileName('x' * 80, t).length, lessThan(60));
    expect(dhammaFileName('../../etc/passwd', t).contains('/'), false);
  });

  test('size estimate follows the length', () {
    final a = dhammaEstimateBytes(60 * 1000);
    final b = dhammaEstimateBytes(120 * 1000);
    expect(b, a * 2);
    expect(a, greaterThan(1000000)); // 760 kbit/s is about 5.7 MB per minute
    expect(a, lessThan(8000000));
  });

  test('job: one held picture, the sermon under it, nothing else', () {
    final job = buildDhammaJob(name: 'n', imagePath: '/c/card.png', audioUri: 'content://a/1', audioMs: 3600000, shape: DhammaShape.tall);
    expect(job['stillImage'], '/c/card.png');
    expect(job['videoUri'], 'file:///c/card.png');
    expect(job['outW'], 720);
    expect(job['outH'], 1280);
    expect(job['originalVolume'], 0.0);
    final pieces = job['pieces'] as List;
    expect(pieces.length, 1);
    expect((pieces.first as Map)['f'], 1);
    expect((pieces.first as Map)['e'], 3600000);
    final lane = ((job['voiceLanes'] as List).first as List).first as Map;
    expect(lane['uri'], 'content://a/1');
    expect(lane['dur'], 3600000);
    expect(job.containsKey('subtitles'), false);
    expect(job['burn'], false);
  });

  test('job refuses an empty sermon', () {
    expect(() => buildDhammaJob(name: 'n', imagePath: '/c.png', audioUri: 'u', audioMs: 0, shape: DhammaShape.wide), throwsArgumentError);
  });

  test('duration text', () {
    expect(dhammaDuration(729000), '12:09');
    expect(dhammaDuration(3729000), '1:02:09');
  });

  test('backdrop index is kept inside the list', () {
    expect(const DhammaCardSpec(title: 't', backdrop: 99).colours, dhammaBackdrops.last);
    expect(const DhammaCardSpec(title: 't', backdrop: -3).colours, dhammaBackdrops.first);
  });
}
