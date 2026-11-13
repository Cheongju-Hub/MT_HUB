// 팀 테스트(11/11)에서 나온 규칙 — 바로 예약 총액(백엔드 PriceEstimator와 같아야 결제 준비에서 금액이 맞는다), 이름·전화번호 입력 규칙
// flutter test test/booking_profile_rules_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/core/profile_rules.dart';
import 'package:space_hub/models/models.dart';

void main() {
  final d = DateTime(2026, 12, 20);

  group('바로 예약 총액', () {
    test('펜션은 1박 가격 × 박수 (당일·1박은 1박)', () {
      expect(estimateBookingTotal('펜션', 680000, 40, 20, d, d), 680000);
      expect(estimateBookingTotal('펜션', 680000, 40, 20, d, d.add(const Duration(days: 1))), 680000);
      expect(estimateBookingTotal('펜션', 680000, 40, 20, d, d.add(const Duration(days: 2))), 1360000);
    });

    test('식당은 1인 가격 × 인원', () {
      expect(estimateBookingTotal('식당', 25000, 40, 20, d, d), 500000);
    });

    test('파티룸·워크숍은 1일 가격 × 일수, 전세버스는 × 일수', () {
      expect(estimateBookingTotal('파티룸', 300000, 30, 20, d, d), 300000);
      expect(estimateBookingTotal('워크숍', 300000, 30, 20, d, d.add(const Duration(days: 1))), 600000);
      expect(estimateBookingTotal('전세버스', 500000, 45, 40, d, d.add(const Duration(days: 1))), 1000000);
    });

    test('계산식 안내는 2회분 이상일 때만', () {
      expect(bookingTotalBreakdown('펜션', 20, d, d.add(const Duration(days: 1))), isNull);
      expect(bookingTotalBreakdown('펜션', 20, d, d.add(const Duration(days: 3))), '× 3박');
      expect(bookingTotalBreakdown('식당', 12, d, d), '× 12명');
    });

    test('식당만 하루짜리 날짜 선택', () {
      expect(isSingleDayCategory('식당'), isTrue);
      expect(isSingleDayCategory('펜션'), isFalse);
    });
  });

  group('이름', () {
    test('완성된 한글·영문 2~20자만', () {
      expect(nameError('조한서'), isNull);
      expect(nameError('Kim Minsu'), isNull);
      expect(nameError('조한서;ㅏㅏㅏ'), isNotNull);
      expect(nameError('조ㅏ'), contains('완성되지 않은'));
      expect(nameError('가'), isNotNull);
      expect(nameError('   '), isNotNull);
      expect(nameError('hans123'), isNull); // 닉네임 숫자는 된다
    });

    test('이름을 안 바꿨으면 검사하지 않는다 — 규칙 밖의 기존 이름이어도 전화번호 저장이 막히지 않게', () {
      expect(nameError('조한서🙂', before: '조한서🙂'), isNull);
      expect(nameError('조한서;ㅏ', before: '조한서'), isNotNull);
    });
  });

  group('전화번호', () {
    test('비워 두거나 01X 10~11자리', () {
      expect(phoneError(''), isNull);
      expect(phoneError('010-5349-8719'), isNull);
      expect(phoneError('01053498719'), isNull);
      expect(phoneError('010-5349-8719ㄹㅇㄴㄹ'), isNull); // 글자는 버리고 숫자만 본다 — 입력칸에서는 아예 못 친다
      expect(phoneError('010-12'), isNotNull);
      expect(phoneError('02-123-4567'), isNotNull);
    });

    test('하이픈을 넣어 보여 준다', () {
      expect(formatPhone('01053498719'), '010-5349-8719');
      expect(formatPhone('0161234567'), '016-123-4567');
      expect(formatPhone('0105'), '010-5');
    });
  });
}
