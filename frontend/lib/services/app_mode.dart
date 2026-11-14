import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_session.dart';
import 'api_service.dart';
import '../models/models.dart' show kPosts;
import '../models/reverse_data.dart' show isMyPost;

/// 손님 모드 / 사장님 모드 — 배달 앱이 손님 앱과 사장님 앱을 나누듯, 한 앱 안에서 보는 화면을 나눈다.
/// 서버에는 역할이 없어서(서비스가 있으면 사장님) 프론트에서만 나눈다.
///  · 직접 고른 적이 없으면 아래 isHostMode 규칙
///  · 홈 위쪽 전환 버튼으로 고르면 계정마다 기억한다
final savedHostMode = ValueNotifier<bool?>(null);

/// 고른 적이 없으면: 서비스가 있고 내가 올린 요청은 없는 사람(사장님만 하는 사람)만 사장님 모드로 시작한다.
/// 요청도 올리는 겸용 계정은 손님 모드로 시작하고 위쪽 버튼으로 바꾼다
bool get isHostMode => savedHostMode.value ?? (ApiService.myServiceCategories().isNotEmpty && !kPosts.any(isMyPost));

String _key() => 'app_mode_host_${UserSession.instance.userId ?? UserSession.instance.email}';

Future<void> loadAppMode() async {
  savedHostMode.value = null; // 다른 계정의 선택이 남지 않게
  try {
    final prefs = await SharedPreferences.getInstance();
    savedHostMode.value = prefs.getBool(_key());
  } catch (_) {
    savedHostMode.value = null;
  }
}

/// 여러 사람이 함께 쓰는 데모 계정(Mock "데모로 둘러보기")은 앞 사람이 고른 모드를 지우고 기본 규칙으로 연다
Future<void> clearHostMode() async {
  savedHostMode.value = null;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key());
  } catch (_) {}
}

Future<void> setHostMode(bool on) async {
  savedHostMode.value = on;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(), on);
  } catch (_) {}
}
