// 전시 빌드가 운영 요청 목록에서 숨기는 자동 테스트 글 제목 규칙 (ApiService.isE2eTestTitle)
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';

void main() {
  test('자동 테스트 글은 숨김 대상', () {
    for (final t in ['e2e 요청 1794353342568', 'e2e 거절 요청', 'e2e 알림 문구', 'e2e 펜션','E2E 요청 1 수정', ' e2e 요청 <script>alert(1)</script>']) {
      expect(ApiService.isE2eTestTitle(t), isTrue, reason: t);
    }
  });

  test('실제 요청은 그대로', () {
    for (final t in ['경영학과 MT 30명 펜션 찾아요', '20명 펜션 찾아요', 'e2e2 동아리 모임', '종강 파티 20명 파티룸']) {
      expect(ApiService.isE2eTestTitle(t), isFalse, reason: t);
    }
  });
}
