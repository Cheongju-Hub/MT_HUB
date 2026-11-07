import 'dart:async';
import 'dart:html' as html;

import '../../models/payment.dart';
import 'toss_result.dart';

/// 팝업으로 토스 결제창을 열고(web/toss_pay.html), 인증이 끝나면 paymentKey를 돌려준다.
/// 사용자가 취소하면 PaymentException(canceled: true), 실패하면 PaymentException.
Future<String> openTossPayment(PaymentPrepare prepare, PayMethod method) async {
  final url = Uri.base.resolve('toss_pay.html').replace(queryParameters: {
    'clientKey': prepare.clientKey ?? '',
    'customerKey': prepare.customerKey ?? '',
    'orderId': prepare.paymentId,
    'orderName': prepare.orderName,
    'amount': '${prepare.amount}',
    'method': method.code,
  }).toString();

  final popup = html.window.open(url, 'spacehub_toss', 'width=520,height=760');
  if (popup.closed ?? true) {
    throw const PaymentException('결제 팝업이 차단됐어요. 브라우저에서 팝업을 허용하고 다시 시도해주세요.');
  }

  final completer = Completer<String>();
  StreamSubscription? messageSub;
  Timer? closeChecker;

  messageSub = html.window.onMessage.listen((event) {
    if (event.origin != html.window.location.origin) return; // 우리 팝업이 보낸 것만 받는다
    final data = event.data;
    if (data is! Map || data['type'] != 'spacehub-toss-result' || completer.isCompleted) return;
    try {
      completer.complete(paymentKeyFromResult(data, prepare));
    } catch (e) {
      completer.completeError(e);
    }
  });

  closeChecker = Timer.periodic(const Duration(milliseconds: 500), (timer) {
    if ((popup.closed ?? true) && !completer.isCompleted) {
      // 결과 메시지가 먼저 오므로, 여기까지 왔으면 사용자가 창을 닫은 것
      completer.completeError(const PaymentException('결제를 취소했어요', canceled: true));
    }
  });

  try {
    return await completer.future;
  } finally {
    messageSub.cancel();
    closeChecker.cancel();
  }
}
