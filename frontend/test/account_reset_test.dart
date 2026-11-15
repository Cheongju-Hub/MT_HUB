import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/reverse_data.dart';
import 'package:space_hub/services/api_service.dart';

/// 로그아웃 뒤 다음 계정에 앞 계정의 화면 데이터가 보이지 않는다 (전시 노트북 — 관람객이 바뀔 때)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('로그아웃하면 알림·요청·서비스·채팅·견적·거절 기록이 비워진다', () async {
    kNotifs.add(const NotifItem(id: 'n1', type: 'chat', title: '앞 사람 알림', body: '', time: '방금', isRead: false));
    kMyQuotes.add({'id': 'q1'});
    myRejectedQuotePosts.add('p1');
    payTarget.value = 'r1';
    openChatRoomId.value = 'c1';
    mutedNotiTypes.add('chat');

    await ApiService.logout();

    expect(kNotifs, isEmpty);
    expect(kMyQuotes, isEmpty);
    expect(kPosts, isEmpty);
    expect(kServices, isEmpty);
    expect(kChatRooms, isEmpty);
    expect(myRejectedQuotePosts, isEmpty);
    expect(mutedNotiTypes, isEmpty);
    expect(payTarget.value, isNull);
    expect(openChatRoomId.value, isNull);
  });
}
