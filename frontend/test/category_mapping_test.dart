import 'package:flutter_test/flutter_test.dart';
import 'package:mthub/services/api_service.dart';

// 백엔드는 새 카테고리 5종(PENSION/CHARTER_BUS/RESTAURANT/WORKSHOP/PARTY_ROOM)만 받는다.
// 화면의 한글 이름이 이 값으로 바뀌는지, 대응이 없는 옛 카테고리는 등록 전에 막히는지 확인한다.
void main() {
  test('등록 가능한 카테고리는 지원 목록에 있다', () {
    for (final label in ['숙소', '버스', '케이터링', '펜션', '전세버스', '식당', '워크숍', '파티룸']) {
      expect(ApiService.isSupportedCategory(label), isTrue, reason: label);
    }
  });

  test('새 카테고리에 대응이 없는 옛 카테고리는 지원하지 않는다', () {
    for (final label in ['장비', '액티비티', '포토', '기타', null, '']) {
      expect(ApiService.isSupportedCategory(label), isFalse, reason: '$label');
    }
  });

  test('안내 문구에 카테고리 이름과 선택 가능한 항목이 들어간다', () {
    final message = ApiService.unsupportedCategoryMessage('장비');
    expect(message, contains('장비'));
    expect(message, contains('숙소'));
  });

  test('서버 메시지가 있는 오류는 그대로 보여주고, 그 외는 기본 문구를 쓴다', () {
    expect(ApiService.errorMessage(ApiException('category: 올바르지 않은 값입니다')), 'category: 올바르지 않은 값입니다');
    expect(ApiService.errorMessage(Exception('socket')), contains('다시 시도'));
  });
}
