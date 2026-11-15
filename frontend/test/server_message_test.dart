import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';

/// 서버 입력 검증 오류의 영어 필드명이 화면에 보이지 않는다
void main() {
  test('필드명 접두어를 뗀다', () {
    expect(ApiService.serverMessage('headcount: 인원수는 1명 이상이어야 합니다.', 'x'), '인원수는 1명 이상이어야 합니다.');
    expect(ApiService.serverMessage('startDate: 시작 날짜는 오늘 이후여야 합니다.', 'x'), '시작 날짜는 오늘 이후여야 합니다.');
    expect(ApiService.serverMessage('options[0].price: 0 이상', 'x'), '0 이상');
  });

  test('보통 문구·빈 문구', () {
    expect(ApiService.serverMessage('이미 견적을 제출했습니다.', 'x'), '이미 견적을 제출했습니다.');
    expect(ApiService.serverMessage('예약 시간: 10:00', 'x'), '예약 시간: 10:00'); // 한글로 시작하면 그대로
    expect(ApiService.serverMessage(null, '요청에 실패했어요'), '요청에 실패했어요');
    expect(ApiService.serverMessage('  ', '요청에 실패했어요'), '요청에 실패했어요');
  });
}
