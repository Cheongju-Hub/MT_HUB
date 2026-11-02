package com.example.mthub.payment.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.payment.dto.PaymentConfirmRequest;
import com.example.mthub.payment.dto.PaymentPrepareRequest;
import com.example.mthub.payment.dto.PaymentPrepareResponse;
import com.example.mthub.payment.dto.PaymentReceiptResponse;
import com.example.mthub.payment.entity.PayMethod;
import com.example.mthub.payment.entity.PayStatus;
import com.example.mthub.payment.gateway.PaymentGateway;
import com.example.mthub.payment.gateway.PaymentGateway.PgApproval;
import com.example.mthub.payment.gateway.PaymentGatewayException;
import com.example.mthub.payment.entity.Payment;
import com.example.mthub.payment.repository.PaymentRepository;
import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.UUID;

// ✅ 결제 흐름: prepare(주문 생성, 금액 확정) -> (PG 결제창) -> confirm(PG 승인, 예약 확정)
// - payment.provider=toss : prepare 가 pgProvider/clientKey/customerKey 를 내려주고, 프론트가 토스 결제창을 띄운 뒤
//   결제창이 돌려준 paymentKey 로 confirm 을 부르면 서버가 토스 승인 API 를 호출한다 (승인에 성공했을 때만 결제 완료 처리)
// - payment.provider=mock(기본) : pgProvider 가 null 이라 프론트가 결제창 없이 바로 confirm 을 호출하고, 서버가 바로 승인한 것으로 본다
@Slf4j
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class PaymentService {

    private static final DateTimeFormatter ORDER_DATE = DateTimeFormatter.ofPattern("yyyyMMdd");

    private final PaymentRepository paymentRepository;
    private final ReservationRepository reservationRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;
    private final PaymentGateway paymentGateway;

    @Transactional
    public PaymentPrepareResponse prepare(Long guestId, PaymentPrepareRequest request) {
        Reservation reservation = reservationRepository.findById(request.reservationId())
                .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));
        checkGuest(reservation, guestId);
        if (reservation.getReservationStatus() == ReservationStatus.CANCELLED) {
            throw new CustomException(ErrorCode.PAYMENT_RESERVATION_CANCELLED);
        }
        if (reservation.getPaymentStatus() == PaymentStatus.PAID) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_PAID);
        }

        // 금액은 화면이 보낸 값이 아니라 예약 정보로 서버가 확정한다 (다르면 프론트가 결제를 멈추고 안내)
        int amount = reservation.getPrice();
        String detail = methodDetail(request.method(), request.cardCompany(), request.installment());

        // 승인 전에 결제 수단만 바꿔 다시 들어오면 같은 주문을 재사용해서 미승인 주문이 쌓이지 않게 한다
        Payment payment = paymentRepository
                .findFirstByReservation_ReservationIdAndStatusOrderByPaymentIdDesc(reservation.getReservationId(), PayStatus.READY)
                .orElse(null);
        if (payment == null) {
            payment = paymentRepository.save(Payment.builder()
                    .orderId(newOrderId())
                    .reservation(reservation)
                    .method(request.method())
                    .methodDetail(detail)
                    .amount(amount)
                    .status(PayStatus.READY)
                    .pgProvider(paymentGateway.provider())
                    .build());
        } else {
            payment.changeMethod(request.method(), detail, amount);
        }

        String orderName = reservation.getServiceTitle() + " · " + reservation.getItemTitle();
        return new PaymentPrepareResponse(payment.getOrderId(), amount, orderName, paymentGateway.provider(),
                paymentGateway.clientKey(), paymentGateway.customerKey(guestId));
    }

    @Transactional
    public PaymentReceiptResponse confirm(Long guestId, PaymentConfirmRequest request) {
        Payment payment = paymentRepository.findByOrderIdForUpdate(request.paymentId())
                .orElseThrow(() -> new CustomException(ErrorCode.PAYMENT_NOT_FOUND));
        Reservation reservation = payment.getReservation();
        checkGuest(reservation, guestId);

        // 같은 주문으로 승인 요청이 다시 오면(재시도) 이미 승인된 결과를 그대로 돌려준다
        if (payment.getStatus() == PayStatus.PAID) {
            return PaymentReceiptResponse.of(payment);
        }
        if (!payment.getAmount().equals(request.amount())) {
            throw new CustomException(ErrorCode.PAYMENT_AMOUNT_MISMATCH);
        }
        if (reservation.getReservationStatus() == ReservationStatus.CANCELLED) {
            throw new CustomException(ErrorCode.PAYMENT_RESERVATION_CANCELLED);
        }
        if (reservation.getPaymentStatus() == PaymentStatus.PAID) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_PAID);
        }

        // PG 승인 — 실패하면 여기서 예외가 나므로 아래의 결제 완료 처리는 일어나지 않는다 (돈도 빠져나가지 않은 상태)
        PgApproval approval = approveAtPg(payment, request);
        try {
            completePayment(payment, reservation, approval);
        } catch (RuntimeException e) {
            // PG 에서는 승인됐는데 우리 쪽 반영이 실패한 경우 — 돈만 빠져나가지 않도록 승인을 취소한다
            cancelAtPgQuietly(payment, approval);
            throw e;
        }
        return PaymentReceiptResponse.of(payment);
    }

    private PgApproval approveAtPg(Payment payment, PaymentConfirmRequest request) {
        boolean usesPg = paymentGateway.provider() != null;
        if (usesPg && (request.paymentKey() == null || request.paymentKey().isBlank())) {
            throw new CustomException(ErrorCode.PAYMENT_KEY_REQUIRED);
        }
        try {
            PgApproval approval = paymentGateway.approve(request.paymentKey(), payment.getOrderId(), payment.getAmount());
            if (approval.totalAmount() != payment.getAmount()) {
                // 서버가 확정한 금액과 다르게 승인됐다면 그대로 두지 않고 취소한다
                cancelAtPgQuietly(payment, approval);
                throw new CustomException(ErrorCode.PAYMENT_AMOUNT_MISMATCH);
            }
            return approval;
        } catch (PaymentGatewayException e) {
            if (e.isUnavailable()) {
                throw new CustomException(ErrorCode.PAYMENT_PG_UNAVAILABLE);
            }
            throw new CustomException(ErrorCode.PAYMENT_PG_REJECTED, "결제 승인에 실패했어요. " + e.getMessage());
        }
    }

    private void cancelAtPgQuietly(Payment payment, PgApproval approval) {
        if (paymentGateway.provider() == null || approval.paymentKey() == null) {
            return;
        }
        try {
            paymentGateway.cancel(approval.paymentKey(), approval.totalAmount(), "결제 처리 오류로 자동 취소",
                    "autocancel-" + payment.getOrderId());
        } catch (RuntimeException ex) {
            // 자동 취소까지 실패했다면 사람이 확인해야 한다 — 운영에서 바로 찾을 수 있게 남긴다
            log.error("PG 자동 취소 실패, 수동 확인 필요: orderId={} paymentKey={}", payment.getOrderId(), approval.paymentKey(), ex);
        }
    }

    private void completePayment(Payment payment, Reservation reservation, PgApproval approval) {
        payment.markPaid(approval.paymentKey(), approval.approvedAt());
        payment.applyPgResult(approval.method(), approval.methodDetail(), approval.receiptUrl());
        reservation.pay();
        if (reservation.getReservationStatus() == ReservationStatus.PENDING) {
            reservation.confirm();
        }
        // 견적 수락으로 생긴 예약이면 결제까지 끝난 것이므로 요청글을 완료 상태로 바꾼다 (홈의 "진행 중"에서 빠지게)
        if (reservation.getQuote() != null) {
            reservation.getQuote().getPost().complete();
        }

        // 호스트에게 결제 완료(예약 확정) 알림
        userRepository.findById(reservation.getHostUserId()).ifPresent(host ->
                notificationService.send(host, NotificationType.RESERVATION_CONFIRMED,
                        reservation.getGuest().getName() + "님이 '" + reservation.getServiceTitle()
                                + " · " + reservation.getItemTitle() + "' 예약 결제를 완료했어요",
                        NotificationTarget.RESERVATION, reservation.getReservationId()));
    }

    private void checkGuest(Reservation reservation, Long guestId) {
        if (!reservation.getGuest().getUserId().equals(guestId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
    }

    // 영수증 화면에 보이는 결제 수단 설명 (예: "신한카드 · 일시불")
    static String methodDetail(PayMethod method, String cardCompany, Integer installment) {
        if (method != PayMethod.CARD) {
            return method.getLabel();
        }
        String company = (cardCompany == null || cardCompany.isBlank()) ? "카드" : cardCompany + "카드";
        String term = (installment == null || installment < 2) ? "일시불" : installment + "개월";
        return company + " · " + term;
    }

    private static String newOrderId() {
        return "pay_" + LocalDate.now().format(ORDER_DATE) + "_"
                + UUID.randomUUID().toString().replace("-", "").substring(0, 10);
    }
}
