import '../../models/payment.dart';

// 앱에서는 웹뷰로 결제창을 띄워야 한다 (카드사 앱 호출 처리 포함) — 앱 작업 때 연결
Future<String> openTossPayment(PaymentPrepare prepare, PayMethod method) async {
  throw const PaymentException('앱 결제는 준비 중이에요. 웹에서 결제해주세요.');
}
