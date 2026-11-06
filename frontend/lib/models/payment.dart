import 'package:flutter/material.dart';

// ════════════════════════════════════════════════
// 결제 모델 — 명세: docs/payment_api.md
// ════════════════════════════════════════════════

/// 결제 수단 — code는 백엔드와 주고받는 값
enum PayMethod {
  kakaopay('KAKAOPAY', '카카오페이', Color(0xFFFEE500), Color(0xFF191919), true),
  naverpay('NAVERPAY', '네이버페이', Color(0xFF03C75A), Colors.white, true),
  tosspay('TOSSPAY', '토스페이', Color(0xFF0064FF), Colors.white, true),
  card('CARD', '신용·체크카드', Color(0xFFECEFF4), Color(0xFF1E2430), false),
  transfer('TRANSFER', '계좌이체', Color(0xFFECEFF4), Color(0xFF1E2430), false),
  mobile('MOBILE', '휴대폰 결제', Color(0xFFECEFF4), Color(0xFF1E2430), false);

  final String code;
  final String label;
  final Color bg;
  final Color fg;
  final bool easyPay; // 간편결제 여부
  const PayMethod(this.code, this.label, this.bg, this.fg, this.easyPay);

  static PayMethod? fromCode(String? code) {
    for (final m in values) {
      if (m.code == code) return m;
    }
    return null;
  }
}

const kCardCompanies = ['신한', '삼성', '현대', 'KB국민', '롯데', '하나', '우리', 'NH농협', 'BC'];

/// 할부는 5만원 이상부터 (국내 카드 공통 기준)
const kInstallmentMinAmount = 50000;
const kInstallmentMonths = [0, 2, 3, 4, 5, 6]; // 0 = 일시불

/// 결제할 대상 — 결제 화면에 넘기는 주문 정보
class CheckoutOrder {
  final String reservationId;
  final String title;       // 예) 가평 숲속 독채 펜션
  final String? optionName; // 예) 독채 1박
  final String? hostName;
  final String? schedule;   // 예) 2026.11.03 — 2026.11.04
  final int? headcount;
  final int amount;         // 원
  const CheckoutOrder({
    required this.reservationId,
    required this.title,
    required this.amount,
    this.optionName,
    this.hostName,
    this.schedule,
    this.headcount,
  });
}

/// POST /payments/prepare 응답 — PG 결제창을 띄우는 데 필요한 값
class PaymentPrepare {
  final String paymentId;  // 우리 서버의 결제 주문번호 (PG orderId로 사용)
  final int amount;        // 서버가 검증한 금액 — 화면 금액과 다르면 결제하지 않는다
  final String orderName;
  final String? pgProvider; // 예) TOSS, PORTONE / null이면 PG 없이 서버 승인 (테스트)
  final String? clientKey;  // PG SDK용 공개 키
  final String? customerKey; // 결제창 구매자 식별 키 (서버가 만들어 준다)
  const PaymentPrepare({required this.paymentId, required this.amount, required this.orderName, this.pgProvider, this.clientKey, this.customerKey});
}

/// POST /payments/confirm 응답 — 결제 완료 영수증
class PaymentReceipt {
  final String paymentId;
  final String reservationId;
  final PayMethod method;
  final String? methodDetail; // 예) 신한카드 · 일시불
  final int amount;
  final DateTime approvedAt;
  final String? receiptUrl;   // PG 매출전표 URL
  const PaymentReceipt({
    required this.paymentId,
    required this.reservationId,
    required this.method,
    required this.amount,
    required this.approvedAt,
    this.methodDetail,
    this.receiptUrl,
  });
}

/// 결제 실패 — 사용자가 PG 창을 닫은 경우는 canceled
class PaymentException implements Exception {
  final String message;
  final bool canceled;
  const PaymentException(this.message, {this.canceled = false});
  @override
  String toString() => message;
}
