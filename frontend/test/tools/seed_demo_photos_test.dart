// 시연 서비스에 대표 사진을 올린다 — seed_demo_data_test로 서비스를 넣은 뒤 실행
//
//   flutter test test/tools/seed_demo_photos_test.dart --dart-define=SEED=true --dart-define-from-file=config/prod.json
//
// · 사진은 assets/demo_photos/NN.jpg (앱 Mock 데모와 같은 파일), 어느 서비스 사진인지는 같은 폴더 sources.txt (모두 Unsplash License)
// · 사진이 이미 있는 서비스는 건너뛴다 (다시 실행해도 같은 사진이 두 번 올라가지 않는다)
// · 사장님 계정은 seed_demo_data_test와 같은 규칙(demoServices에 처음 나온 순서대로 demo-host-N)
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/demo_catalog.dart';

const _run = bool.fromEnvironment('SEED');
const _password = 'spacehub2026';
const _dir = 'assets/demo_photos'; // 앱 Mock 데모와 같은 사진

// 서버는 IP마다 로그인을 분당 30번까지만 받는다 — 시드와 같은 방식으로 늦춘다
final _loginTimes = <DateTime>[];
Future<void> _paceLogin() async {
  final now = DateTime.now();
  _loginTimes.removeWhere((t) => now.difference(t) > const Duration(seconds: 61));
  if (_loginTimes.length >= 25) {
    await Future.delayed(_loginTimes.first.add(const Duration(seconds: 61)).difference(now));
    _loginTimes.removeAt(0);
  }
  _loginTimes.add(DateTime.now());
}

/// sources.txt의 "NN 서비스 이름 | photo-id | 페이지" 줄 → 서비스 이름별 사진 파일
Map<String, String> _photoFiles() {
  final map = <String, String>{};
  for (final line in File('$_dir/sources.txt').readAsLinesSync()) {
    if (line.startsWith('#') || !line.contains('|')) continue;
    final head = line.split('|').first.trim(); // "01 대청호 호수뷰 단체펜션"
    final no = head.substring(0, 2);
    map[head.substring(3).trim()] = '$_dir/$no.jpg';
  }
  return map;
}

void main() {
  test('시연 서비스 사진 올리기', () async {
    final photos = _photoFiles();
    final hostEmail = <String, String>{};
    String? loggedIn;
    var uploaded = 0;
    for (final s in demoServices) {
      final email = hostEmail.putIfAbsent(s.host, () => 'demo-host-${hostEmail.length + 1}@spacehub.test');
      final path = photos[s.title];
      if (path == null || !File(path).existsSync()) {
        // ignore: avoid_print
        print('사진 없음: ${s.title}');
        continue;
      }
      if (loggedIn != email) {
        await _paceLogin();
        expect(await ApiService.login(email, _password), isTrue, reason: '$email 로그인 실패 — seed_demo_data_test를 먼저 실행하세요');
        loggedIn = email;
      }
      final mine = (await ApiService.fetchMyServices()).where((m) => m.title == s.title).firstOrNull;
      if (mine == null) {
        // ignore: avoid_print
        print('서비스 없음(시드 먼저): ${s.title}');
        continue;
      }
      if (mine.images.isNotEmpty) {
        // ignore: avoid_print
        print('건너뜀(사진 있음): ${s.title}');
        continue;
      }
      expect(await ApiService.addServiceImages(mine.id, [XFile(path)]), isNotEmpty, reason: '${s.title} 사진 올리기 실패');
      uploaded++;
      // ignore: avoid_print
      print('사진 올림: ${s.title}');
    }
    // ignore: avoid_print
    print('끝: $uploaded곳에 사진을 올렸어요');
  }, skip: _run ? false : 'SEED=true 로 실행하세요 (실제 서버에 사진을 올려요)', timeout: const Timeout(Duration(minutes: 10)));
}
