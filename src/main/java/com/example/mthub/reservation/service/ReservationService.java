package com.example.mthub.reservation.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.payment.entity.PayStatus;
import com.example.mthub.payment.entity.Payment;
import com.example.mthub.payment.repository.PaymentRepository;
import com.example.mthub.post.entity.PostStatus;
import com.example.mthub.reservation.dto.RefundPreviewResponse;
import com.example.mthub.reservation.dto.ReservationCreateRequest;
import com.example.mthub.reservation.dto.ReservationResponse;
import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.ServiceOptionRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ReservationService {

    private final ReservationRepository reservationRepository;
    private final ServiceOptionRepository serviceOptionRepository;
    private final UserRepository userRepository;
    private final PaymentRepository paymentRepository;
    private final NotificationService notificationService;
    private final RefundPolicy refundPolicy;

    @Transactional
    public ReservationResponse createReservation(Long guestId, ReservationCreateRequest request) {
        User guest = userRepository.findById(guestId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        ServiceOption option = serviceOptionRepository.findById(request.getOptionId())
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND));

        if (request.getHeadcount() > option.getCapacity()) {
            throw new CustomException(ErrorCode.HEADCOUNT_EXCEEDS_CAPACITY);
        }

        Reservation reservation = Reservation.builder()
                .guest(guest)
                .serviceOption(option)
                .startDate(request.getStartDate())
                .endDate(request.getEndDate())
                .headcount(request.getHeadcount())
                .reservationStatus(ReservationStatus.PENDING)
                .paymentStatus(PaymentStatus.PENDING)
                .build();

        return new ReservationResponse(reservationRepository.save(reservation));
    }

    public List<ReservationResponse> getMyReservations(Long guestId) {
        return reservationRepository.findByGuest_UserId(guestId).stream()
                .map(ReservationResponse::new)
                .toList();
    }

    public List<ReservationResponse> getHostReservations(Long hostId) {
        return reservationRepository.findAllByHostUserId(hostId).stream()
                .map(ReservationResponse::new)
                .toList();
    }

    public ReservationResponse getReservation(Long userId, Long reservationId) {
        Reservation reservation = getReservationOrThrow(reservationId);
        checkGuestOrHostPermission(reservation, userId);
        return new ReservationResponse(reservation);
    }

    @Transactional
    public ReservationResponse confirmReservation(Long hostId, Long reservationId) {
        Reservation reservation = getReservationOrThrow(reservationId);
        checkHostPermission(reservation, hostId);

        if (reservation.getReservationStatus() != ReservationStatus.PENDING) {
            throw new CustomException(ErrorCode.RESERVATION_NOT_PENDING);
        }

        reservation.confirm();
        return new ReservationResponse(reservation);
    }

    @Transactional
    public ReservationResponse payReservation(Long guestId, Long reservationId) {
        Reservation reservation = getReservationOrThrow(reservationId);
        if (!reservation.getGuest().getUserId().equals(guestId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        if (reservation.getReservationStatus() == ReservationStatus.CANCELLED) {
            throw new CustomException(ErrorCode.PAYMENT_RESERVATION_CANCELLED);
        }
        if (reservation.getPaymentStatus() != PaymentStatus.PENDING) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_PAID);
        }

        // 🔄 실제 PG 연동 시: 여기서 결제 승인 API를 호출한 뒤 성공 시에만 pay() 호출
        reservation.pay();
        return new ReservationResponse(reservation);
    }

    /**
     * 예약 취소 — 게스트와 호스트 모두 대기(PENDING)/확정(CONFIRMED) 상태에서 이용 시작일 전까지 취소할 수 있다.
     * 결제한 예약이면 환불 규정(RefundPolicy)에 따라 환불 금액을 정해 같이 처리한다.
     */
    @Transactional
    public ReservationResponse cancelReservation(Long userId, Long reservationId, String reason) {
        // 같은 예약을 동시에 두 번 취소(더블 클릭, 재시도)해도 환불이 두 번 되지 않도록 행을 잠근다
        Reservation reservation = reservationRepository.findByIdForUpdate(reservationId)
                .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));
        checkGuestOrHostPermission(reservation, userId);
        checkCancellable(reservation, LocalDate.now());

        boolean byGuest = reservation.getGuest().getUserId().equals(userId);

        RefundPlan plan = planRefund(reservation, !byGuest);

        reservation.cancel(reason, byGuest ? "GUEST" : "HOST");
        int refunded = applyRefund(plan, reservation);

        // 결제까지 끝나 "완료"였던 요청글은 취소로 완료가 아니게 된다 — 수락(마감) 상태로 되돌린다
        if (reservation.getQuote() != null && reservation.getQuote().getPost().getStatus() == PostStatus.COMPLETED) {
            reservation.getQuote().getPost().close();
        }

        notifyCancellation(reservation, byGuest, refunded);
        return new ReservationResponse(reservation);
    }

    /** 지금 취소하면 얼마가 환불되는지 — 취소 버튼을 누르기 전에 화면에서 보여준다 */
    public RefundPreviewResponse getRefundPreview(Long userId, Long reservationId) {
        Reservation reservation = getReservationOrThrow(reservationId);
        checkGuestOrHostPermission(reservation, userId);

        LocalDate today = LocalDate.now();
        if (reservation.getReservationStatus() == ReservationStatus.CANCELLED) {
            return RefundPreviewResponse.notCancellable(reservationId, ErrorCode.RESERVATION_ALREADY_CANCELLED.getMessage());
        }
        if (isStarted(reservation, today)) {
            return RefundPreviewResponse.notCancellable(reservationId, ErrorCode.RESERVATION_ALREADY_STARTED.getMessage());
        }

        boolean byHost = !reservation.getGuest().getUserId().equals(userId);
        Long daysBefore = reservation.getStartDate() == null ? null : ChronoUnit.DAYS.between(today, reservation.getStartDate());
        if (reservation.getPaymentStatus() != PaymentStatus.PAID) {
            return RefundPreviewResponse.unpaid(reservationId, daysBefore, byHost);
        }
        RefundPolicy.Quote quote = refundPolicy.quote(paidAmountOf(reservation), reservation.getStartDate(), today, byHost);
        return RefundPreviewResponse.paid(reservationId, quote.paidAmount(), quote.refundPercent(),
                quote.refundAmount(), quote.daysBefore(), byHost);
    }

    private void checkCancellable(Reservation reservation, LocalDate today) {
        if (reservation.getReservationStatus() == ReservationStatus.CANCELLED) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_CANCELLED);
        }
        if (isStarted(reservation, today)) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_STARTED);
        }
    }

    // 이용 시작일이 오늘보다 앞이면 이미 이용이 시작된 예약 (시작일 당일은 취소할 수 있고 환불 규정의 마지막 단계가 적용된다)
    private boolean isStarted(Reservation reservation, LocalDate today) {
        return reservation.getStartDate() != null && reservation.getStartDate().isBefore(today);
    }

    /** 환불 계획 — 결제 기록(없을 수 있음), 실제 결제 금액, 돌려줄 금액 */
    private record RefundPlan(Payment payment, int paidAmount, int refundAmount) {
    }

    /** 결제한 예약이면 환불 규정대로 돌려줄 금액을 정한다 (결제 전이면 null) */
    private RefundPlan planRefund(Reservation reservation, boolean cancelledByHost) {
        if (reservation.getPaymentStatus() != PaymentStatus.PAID) {
            return null;
        }
        Payment payment = paidPaymentOf(reservation);
        // 실제로 결제된 금액 — 결제 기록이 있으면 그 금액, 없으면(예전 방식으로 결제 처리된 예약) 예약 금액
        int paidAmount = payment != null ? payment.getAmount() : reservation.getPrice();
        RefundPolicy.Quote quote = refundPolicy.quote(paidAmount, reservation.getStartDate(), LocalDate.now(), cancelledByHost);
        return new RefundPlan(payment, paidAmount, quote.refundAmount());
    }

    /** 환불 결과를 예약/결제 기록에 반영하고 환불한 금액을 돌려준다 (결제 전이거나 환불이 0원이면 0 — 결제는 유지된 채 예약만 취소) */
    private int applyRefund(RefundPlan plan, Reservation reservation) {
        if (plan == null || plan.refundAmount() <= 0) {
            return 0;
        }
        LocalDateTime now = LocalDateTime.now();
        reservation.refund(plan.refundAmount(), plan.paidAmount(), now);
        if (plan.payment() != null) {
            plan.payment().markRefunded(plan.refundAmount(), now);
        }
        return plan.refundAmount();
    }

    private Payment paidPaymentOf(Reservation reservation) {
        return paymentRepository
                .findFirstByReservation_ReservationIdAndStatusOrderByPaymentIdDesc(reservation.getReservationId(), PayStatus.PAID)
                .orElse(null);
    }

    // 실제로 결제된 금액 — 결제 기록이 있으면 그 금액, 없으면(예전 방식으로 결제 처리된 예약) 예약 금액
    private int paidAmountOf(Reservation reservation) {
        Payment payment = paidPaymentOf(reservation);
        return payment != null ? payment.getAmount() : reservation.getPrice();
    }

    private void notifyCancellation(Reservation reservation, boolean byGuest, int refunded) {
        String itemName = "'" + reservation.getServiceTitle() + " · " + reservation.getItemTitle() + "'";
        if (byGuest) {
            userRepository.findById(reservation.getHostUserId()).ifPresent(host ->
                    notificationService.send(host, NotificationType.RESERVATION_CANCELLED,
                            reservation.getGuest().getName() + "님이 " + itemName + " 예약을 취소했어요"));
        } else {
            String refundText = refunded > 0 ? " 결제하신 " + String.format("%,d", refunded) + "원은 환불돼요." : "";
            notificationService.send(reservation.getGuest(), NotificationType.RESERVATION_CANCELLED,
                    reservation.getHostName() + "님이 " + itemName + " 예약을 취소했어요." + refundText);
        }
    }

    private void checkHostPermission(Reservation reservation, Long userId) {
        if (!reservation.getHostUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
    }

    private void checkGuestOrHostPermission(Reservation reservation, Long userId) {
        Long guestId = reservation.getGuest().getUserId();
        if (!guestId.equals(userId) && !reservation.getHostUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
    }

    private Reservation getReservationOrThrow(Long reservationId) {
        return reservationRepository.findById(reservationId)
                .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));
    }
}
