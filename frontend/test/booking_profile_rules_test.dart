// 팀 테스트(11/11)에서 나온 규칙 — 바로 예약 총액(백엔드 PriceEstimator와 같아야 결제 준비에서 금액이 맞는다), 이름·전화번호 입력 규칙
// flutter test test/booking_profile_rules_test.dart
import 'package:flutter/material.dart' show DateTimeRange;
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

  // 11/14 로직 점검 — 백엔드 DateAvailability와 같은 겹침 규칙, 이용일이 지난 예약
  group('예약 날짜 겹침', () {
    // 다른 손님이 12/22 입실 · 12/24 퇴실(2박) — 서버는 묵는 밤 12/22·12/23만 예약된 날로 준다
    const option = ServiceOptionData(id: '1', name: '독채', price: 680000, capacity: 40);
    final detail = OptionDetail(option: option, priceUnit: '1박', bookedPeriods: [DateTimeRange(start: DateTime(2026, 12, 22), end: DateTime(2026, 12, 23))]);

    test('펜션은 다른 손님 입실일에 퇴실할 수 있다', () {
      expect(detail.overlapsBooked(d, DateTime(2026, 12, 22), lastDayFree: !occupiesLastDay('펜션')), isFalse);
      expect(detail.overlapsBooked(DateTime(2026, 12, 24), DateTime(2026, 12, 26), lastDayFree: true), isFalse); // 퇴실일 입실
    });

    test('펜션도 묵는 밤이 겹치면 막는다', () {
      expect(detail.overlapsBooked(d, DateTime(2026, 12, 23), lastDayFree: true), isTrue);
      expect(detail.overlapsBooked(DateTime(2026, 12, 23), DateTime(2026, 12, 23), lastDayFree: true), isTrue); // 당일 1박
    });

    test('차량·대관은 마지막 날까지 쓴다', () {
      expect(occupiesLastDay('전세버스'), isTrue);
      expect(detail.overlapsBooked(d, DateTime(2026, 12, 22), lastDayFree: !occupiesLastDay('워크숍')), isTrue);
    });
  });

  group('이용일이 지난 예약', () {
    final today = DateTime(2026, 11, 14, 23, 50);
    test('시작일이 오늘보다 앞이면 지난 예약, 오늘은 아직 아님', () {
      expect(reservationStarted('2026-11-13', now: today), isTrue);
      expect(reservationStarted('2026-11-14', now: today), isFalse);
      expect(reservationStarted('2026-11-15', now: today), isFalse);
    });
    test('날짜가 없으면(일정 협의) 막지 않는다', () {
      expect(reservationStarted(null, now: today), isFalse);
      expect(reservationStarted('', now: today), isFalse);
    });
  });
}
