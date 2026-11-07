import '../models/payment.dart';
import 'api_service.dart';
import 'toss/toss_popup.dart';

// ════════════════════════════════════════════════
// PG 결제창 — 결제 흐름의 2단계
//   1) ApiService.preparePayment   : 서버가 주문번호·금액 확정
//   2) PaymentGateway.request      : PG 결제창에서 사용자 인증 → paymentKey
//   3) ApiService.confirmPayment   : 서버가 PG에 승인 요청 → 영수증
//
// 토스: 웹은 팝업, 앱은 WebView로 같은 결제창(web/toss_pay.html)을 연다 (lib/services/toss/).
// ════════════════════════════════════════════════
class PaymentGateway {
  PaymentGateway._();

  /// 성공 시 PG가 발급한 paymentKey, PG 없이 서버 승인하는 모드면 null
  static Future<String?> request({
    required PaymentPrepare prepare,
    required PayMethod method,
    String? cardCompany,
    int installment = 0,
  }) async {
    if (ApiService.isMockMode) {
      await Future.delayed(const Duration(milliseconds: 1200));
      return 'mock_pk_${prepare.paymentId}';
    }
    if (prepare.pgProvider == null) {
      // 백엔드가 PG 없이 바로 승인 처리하는 테스트 단계
      return null;
    }
    if (prepare.pgProvider == 'TOSS') return openTossPayment(prepare, method);
    throw const PaymentException('아직 연결되지 않은 결제사예요. 잠시 후 다시 시도해주세요.');
  }
}
