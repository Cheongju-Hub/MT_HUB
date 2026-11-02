package com.example.mthub.reservation.dto;

import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import lombok.Getter;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Getter
public class ReservationResponse {

    private final Long reservationId;
    private final Long guestId;
    private final String guestName;
    private final Long optionId;
    private final Long quoteId;
    private final Long postId; // 견적 수락으로 생긴 예약이면 원래 요청 글 ID, 즉시 예약이면 null
    private final String optionName;
    private final String serviceTitle;
    private final Integer price;
    private final Long hostId;
    private final String hostName;
    private final LocalDate startDate;
    private final LocalDate endDate;
    private final Integer headcount;
    private final ReservationStatus reservationStatus;
    private final PaymentStatus paymentStatus;
    private final String cancelReason;
    private final String cancelledBy;
    private final Integer refundAmount;      // 결제 후 취소해서 돌려받은 금액 (없으면 null)
    private final LocalDateTime refundedAt;

    public ReservationResponse(Reservation reservation) {
        this.reservationId = reservation.getReservationId();
        this.guestId = reservation.getGuest().getUserId();
        this.guestName = reservation.getGuest().getName();
        this.optionId = reservation.getServiceOption() != null ? reservation.getServiceOption().getOptionId() : null;
        this.quoteId = reservation.getQuote() != null ? reservation.getQuote().getQuoteId() : null;
        this.postId = reservation.getQuote() != null ? reservation.getQuote().getPost().getPostId() : null;
        this.optionName = reservation.getItemTitle();
        this.serviceTitle = reservation.getServiceTitle();
        this.price = reservation.getPrice();
        this.hostId = reservation.getHostUserId();
        this.hostName = reservation.getHostName();
        this.startDate = reservation.getStartDate();
        this.endDate = reservation.getEndDate();
        this.headcount = reservation.getHeadcount();
        this.reservationStatus = reservation.getReservationStatus();
        this.paymentStatus = reservation.getPaymentStatus();
        this.cancelReason = reservation.getCancelReason();
        this.cancelledBy = reservation.getCancelledBy();
        this.refundAmount = reservation.getRefundAmount();
        this.refundedAt = reservation.getRefundedAt();
    }
}
