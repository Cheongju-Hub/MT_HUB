package com.example.mthub.reservation.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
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

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ReservationService {

    private final ReservationRepository reservationRepository;
    private final ServiceOptionRepository serviceOptionRepository;
    private final UserRepository userRepository;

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
        if (reservation.getPaymentStatus() != PaymentStatus.PENDING) {
            throw new CustomException(ErrorCode.RESERVATION_ALREADY_PAID);
        }

        // 🔄 실제 PG 연동 시: 여기서 결제 승인 API를 호출한 뒤 성공 시에만 pay() 호출
        reservation.pay();
        return new ReservationResponse(reservation);
    }

    @Transactional
    public ReservationResponse cancelReservation(Long userId, Long reservationId, String reason) {
        Reservation reservation = getReservationOrThrow(reservationId);
        checkGuestOrHostPermission(reservation, userId);

        if (reservation.getReservationStatus() != ReservationStatus.PENDING) {
            throw new CustomException(ErrorCode.RESERVATION_NOT_PENDING);
        }

        String cancelledBy = reservation.getGuest().getUserId().equals(userId) ? "GUEST" : "HOST";
        reservation.cancel(reason, cancelledBy);
        return new ReservationResponse(reservation);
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
