import '../../models/payment.dart';

/// 결제창(web/toss_pay.html)이 돌려준 결과 → paymentKey. 웹 팝업과 앱 WebView가 함께 쓴다.
/// 사용자가 취소했으면 PaymentException(canceled: true), 실패하면 PaymentException.
String paymentKeyFromResult(Map<dynamic, dynamic> data, PaymentPrepare prepare) {
  if (data['status'] != 'success') {
    final code = data['code'];
    if (code == 'PAY_PROCESS_CANCELED' || code == 'USER_CANCEL') {
      throw const PaymentException('결제를 취소했어요', canceled: true);
    }
    throw PaymentException('${data['message'] ?? '결제에 실패했어요. 잠시 후 다시 시도해주세요'}');
  }
  // 결제창이 돌려준 주문·금액이 서버가 정한 값과 같은지 확인 (서버도 다시 확인한다)
  if (data['orderId'] != prepare.paymentId || data['amount'] != prepare.amount) {
    throw const PaymentException('결제 금액이 일치하지 않아요. 다시 시도해주세요');
  }
  return data['paymentKey'] as String;
}

/// 결제창에서 넘어온 앱 호출 주소 → 실제로 열 주소와, 앱이 없을 때 스토어로 보낼 패키지
class AppLink {
  final Uri uri;
  final String? package;
  const AppLink(this.uri, this.package);
}

/// `intent://경로#Intent;scheme=앱;package=패키지;end` 형식을 `앱://경로`로 바꾼다.
/// 카드사·간편결제 앱은 대부분 이 형식으로 호출된다. 읽을 수 없으면 null
AppLink? parseAppLink(String url) {
  if (!url.startsWith('intent:')) {
    final uri = Uri.tryParse(url);
    return uri == null ? null : AppLink(uri, null);
  }
  final hash = url.indexOf('#Intent;');
  if (hash < 0) return null;
  String? scheme;
  String? package;
  for (final part in url.substring(hash + '#Intent;'.length).split(';')) {
    if (part.startsWith('scheme=')) scheme = part.substring('scheme='.length);
    if (part.startsWith('package=')) package = part.substring('package='.length);
  }
  if (scheme == null || scheme.isEmpty) return null;
  final uri = Uri.tryParse('$scheme:${url.substring('intent:'.length, hash)}');
  return uri == null ? null : AppLink(uri, package);
}
