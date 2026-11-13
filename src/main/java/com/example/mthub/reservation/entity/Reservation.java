package com.example.mthub.reservation.entity;

import com.example.mthub.common.BaseTimeEntity;
import com.example.mthub.quote.entity.Quote;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "reservations")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Reservation extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long reservationId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "guest_id", nullable = false)
    private User guest;

    // ✅ 즉시예약(ServiceOption)과 견적수락(Quote) 중 정확히 하나만 설정됨
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "option_id")
    private ServiceOption serviceOption;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "quote_id")
    private Quote quote;

    @Column(name = "start_date")
    private LocalDate startDate;

    @Column(name = "end_date")
    private LocalDate endDate;

    @Column(name = "people_count")
    private Integer headcount;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private ReservationStatus reservationStatus;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PaymentStatus paymentStatus;

    @Column(name = "cancel_reason", columnDefinition = "TEXT")
    private String cancelReason;

    @Column(name = "cancelled_by", length = 10)
    private String cancelledBy;

    // 결제 후 취소했을 때 돌려준 금액 (환불이 없었으면 null)
    @Column(name = "refund_amount")
    private Integer refundAmount;

    @Column(name = "refunded_at")
    private LocalDateTime refundedAt;

    // 바로 예약의 결제 금액 — 옵션 단위 가격 × 박수/일수/인원 (예약할 때 정함, 통합테스트 I-02)
    // 이 값이 생기기 전의 예약과 견적 수락 예약은 null
    @Column(name = "total_price")
    private Integer totalPrice;

    // ✅ 즉시예약/견적수락 두 경로를 호출부에서 매번 분기하지 않도록 여기서 통일해서 제공
    public Long getHostUserId() {
        return serviceOption != null
                ? serviceOption.getHostService().getHost().getUserId()
                : quote.getHost().getUserId();
    }

    public String getHostName() {
        return serviceOption != null
                ? serviceOption.getHostService().getHost().getName()
                : quote.getHost().getName();
    }

    public String getItemTitle() {
        return serviceOption != null ? serviceOption.getName() : quote.getPost().getTitle();
    }

    public String getServiceTitle() {
        return serviceOption != null ? serviceOption.getHostService().getTitle() : quote.getPost().getTitle();
    }

    /** 결제할 금액 — 바로 예약은 예약할 때 정한 총액(없으면 옵션 가격), 견적 수락 예약은 견적 금액 */
    public Integer getPrice() {
        if (serviceOption == null) return quote.getPrice();
        return totalPrice != null ? totalPrice : serviceOption.getPrice();
    }

    public void confirm() {
        this.reservationStatus = ReservationStatus.CONFIRMED;
    }

    public void pay() {
        this.paymentStatus = PaymentStatus.PAID;
    }

    public void cancel(String reason, String cancelledBy) {
        this.reservationStatus = ReservationStatus.CANCELLED;
        this.cancelReason = reason;
        this.cancelledBy = cancelledBy;
    }

    /** 결제한 금액 중 refundAmount 를 환불 처리한다 — 결제한 금액 전부면 REFUNDED, 일부면 PARTIAL_REFUNDED */
    public void refund(int refundAmount, int paidAmount, LocalDateTime refundedAt) {
        this.refundAmount = refundAmount;
        this.refundedAt = refundedAt;
        this.paymentStatus = refundAmount >= paidAmount ? PaymentStatus.REFUNDED : PaymentStatus.PARTIAL_REFUNDED;
    }
}
