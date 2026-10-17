import '../models/payment.dart';
import 'api_service.dart';

// ════════════════════════════════════════════════
// PG 결제창 — 결제 흐름의 2단계
//   1) ApiService.preparePayment   : 서버가 주문번호·금액 확정
//   2) PaymentGateway.request      : PG 결제창에서 사용자 인증 → paymentKey
//   3) ApiService.confirmPayment   : 서버가 PG에 승인 요청 → 영수증
//
// 🔄 PG 연동 시 request() 내부만 교체하면 된다.
//    (예: 토스페이먼츠 결제위젯 / 포트원 SDK를 웹뷰·JS interop로 호출하고
//     성공 콜백의 paymentKey(포트원은 txId)를 돌려준다.)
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
    // 🔄 여기서 prepare.pgProvider에 맞는 PG SDK 호출
    throw const PaymentException('아직 연결되지 않은 결제사예요. 잠시 후 다시 시도해주세요.');
  }
}
