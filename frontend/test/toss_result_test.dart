// 토스 결제창 결과 해석과 카드사 앱 호출 주소 변환
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/payment.dart';
import 'package:space_hub/services/toss/toss_result.dart';

void main() {
  const prepare = PaymentPrepare(paymentId: 'order-1', amount: 50000, orderName: '예약');

  group('결제 결과', () {
    test('성공이면 paymentKey를 돌려준다', () {
      final key = paymentKeyFromResult({'status': 'success', 'paymentKey': 'pk', 'orderId': 'order-1', 'amount': 50000}, prepare);
      expect(key, 'pk');
    });

    test('주문번호나 금액이 다르면 거부한다', () {
      expect(() => paymentKeyFromResult({'status': 'success', 'paymentKey': 'pk', 'orderId': 'other', 'amount': 50000}, prepare), throwsA(isA<PaymentException>()));
      expect(() => paymentKeyFromResult({'status': 'success', 'paymentKey': 'pk', 'orderId': 'order-1', 'amount': 1}, prepare), throwsA(isA<PaymentException>()));
    });

    test('사용자 취소는 실패와 구분한다', () {
      expect(
        () => paymentKeyFromResult({'status': 'fail', 'code': 'USER_CANCEL'}, prepare),
        throwsA(isA<PaymentException>().having((e) => e.canceled, 'canceled', isTrue)),
      );
      expect(
        () => paymentKeyFromResult({'status': 'fail', 'code': 'X', 'message': '한도 초과'}, prepare),
        throwsA(isA<PaymentException>().having((e) => e.canceled, 'canceled', isFalse)),
      );
    });
  });

  group('앱 호출 주소', () {
    test('intent 주소를 앱 주소와 패키지로 바꾼다', () {
      final link = parseAppLink('intent://pay?id=1#Intent;scheme=ispmobile;package=kvp.jjy.MispAndroid320;end');
      expect(link!.uri.toString(), 'ispmobile://pay?id=1');
      expect(link.package, 'kvp.jjy.MispAndroid320');
    });

    test('일반 앱 주소는 그대로 쓴다', () {
      final link = parseAppLink('kakaotalk://kakaopay/pg?url=x');
      expect(link!.uri.scheme, 'kakaotalk');
      expect(link.package, isNull);
    });

    test('읽을 수 없는 intent는 null', () {
      expect(parseAppLink('intent://pay#Intent;package=a;end'), isNull);
      expect(parseAppLink('intent://pay'), isNull);
    });
  });
}
