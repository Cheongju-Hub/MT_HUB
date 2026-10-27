package com.example.mthub.payment.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.payment.dto.PaymentConfirmRequest;
import com.example.mthub.payment.dto.PaymentPrepareRequest;
import com.example.mthub.payment.dto.PaymentPrepareResponse;
import com.example.mthub.payment.dto.PaymentReceiptResponse;
import com.example.mthub.payment.entity.PayMethod;
import com.example.mthub.payment.entity.PayStatus;
import com.example.mthub.payment.entity.Payment;
import com.example.mthub.payment.repository.PaymentRepository;
import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.UUID;

// ✅ 결제 흐름: prepare(주문 생성, 금액 확정) -> (PG 결제창) -> confirm(승인, 예약 확정)
// 지금은 PG 가 없는 테스트 단계라 pgProvider 를 null 로 내려 프론트가 결제창 없이 바로 confirm 을 호출한다.
// 🔄 실제 PG 연동 시: prepare 응답에 pgProvider/clientKey 를 채우고, confirm 에서 paymentKey 로 PG 승인 API 를 호출한 뒤 성공했을 때만 markPaid 한다
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class PaymentService {

    private static final DateTimeFormatter ORDER_DATE = DateTimeFormatter.ofPattern("yyyyMMdd");

    private final PaymentRepository paymentRepository;
    private final ReservationRepository reservationRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;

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
                    .build());
        } else {
            payment.changeMethod(request.method(), detail, amount);
        }

        String orderName = reservation.getServiceTitle() + " · " + reservation.getItemTitle();
        return new PaymentPrepareResponse(payment.getOrderId(), amount, orderName, payment.getPgProvider(), null);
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

        payment.markPaid(request.paymentKey(), LocalDateTime.now());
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
                                + " · " + reservation.getItemTitle() + "' 예약 결제를 완료했어요"));

        return PaymentReceiptResponse.of(payment);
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
