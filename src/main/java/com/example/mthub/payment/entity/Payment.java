package com.example.mthub.payment.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.reservation.entity.Reservation;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDateTime;

// ✅ 결제 주문 — prepare 에서 만들고 confirm 에서 승인한다. 예약 금액은 서버가 확정해서 amount 에 저장
@Entity
@Table(name = "payments")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Payment extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long paymentId;

    // 클라이언트와 PG 에 노출되는 결제 주문번호 (프론트에서는 paymentId 라는 이름으로 사용)
    @Column(name = "order_id", nullable = false, unique = true, length = 64)
    private String orderId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "reservation_id", nullable = false)
    private Reservation reservation;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PayMethod method;

    @Column(name = "method_detail", length = 100)
    private String methodDetail;

    @Column(nullable = false)
    private Integer amount;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PayStatus status;

    @Column(name = "pg_provider", length = 30)
    private String pgProvider;

    @Column(name = "payment_key", length = 200)
    private String paymentKey;

    @Column(name = "approved_at")
    private LocalDateTime approvedAt;

    // PG 가 주는 영수증 주소 (PG 없이 승인한 결제는 null)
    @Column(name = "receipt_url", length = 500)
    private String receiptUrl;

    // 예약 취소로 환불된 금액과 시각 (환불이 없으면 null)
    @Column(name = "refunded_amount")
    private Integer refundedAmount;

    @Column(name = "refunded_at")
    private LocalDateTime refundedAt;

    // 승인 전에 결제 수단을 바꿔서 다시 prepare 하는 경우 같은 주문을 재사용
    public void changeMethod(PayMethod method, String methodDetail, Integer amount) {
        this.method = method;
        this.methodDetail = methodDetail;
        this.amount = amount;
    }

    public void markPaid(String paymentKey, LocalDateTime approvedAt) {
        this.status = PayStatus.PAID;
        this.paymentKey = paymentKey;
        this.approvedAt = approvedAt;
    }

    // PG 가 알려준 실제 결제 수단/영수증을 반영한다 (PG 가 모르는 수단이면 화면에서 고른 값을 유지)
    public void applyPgResult(PayMethod method, String methodDetail, String receiptUrl) {
        if (method != null) {
            this.method = method;
        }
        if (methodDetail != null) {
            this.methodDetail = methodDetail;
        }
        this.receiptUrl = receiptUrl;
    }

    // PG 결제를 환불할 때는 이 메서드를 부르기 전에 PG 의 결제 취소 API 를 먼저 호출하고, 성공했을 때만 반영한다
    public void markRefunded(int refundedAmount, LocalDateTime refundedAt) {
        this.refundedAmount = refundedAmount;
        this.refundedAt = refundedAt;
        this.status = refundedAmount >= this.amount ? PayStatus.REFUNDED : PayStatus.PARTIAL_REFUNDED;
    }
}
