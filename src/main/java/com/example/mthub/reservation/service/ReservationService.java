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
    public ReservationResponse cancelReservation(Long userId, Long reservationId) {
        Reservation reservation = getReservationOrThrow(reservationId);
        checkGuestOrHostPermission(reservation, userId);

        if (reservation.getReservationStatus() != ReservationStatus.PENDING) {
            throw new CustomException(ErrorCode.RESERVATION_NOT_PENDING);
        }

        reservation.cancel();
        return new ReservationResponse(reservation);
    }

    private void checkHostPermission(Reservation reservation, Long userId) {
        Long hostId = reservation.getServiceOption().getHostService().getHost().getUserId();
        if (!hostId.equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
    }

    private void checkGuestOrHostPermission(Reservation reservation, Long userId) {
        Long guestId = reservation.getGuest().getUserId();
        Long hostId = reservation.getServiceOption().getHostService().getHost().getUserId();
        if (!guestId.equals(userId) && !hostId.equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
    }

    private Reservation getReservationOrThrow(Long reservationId) {
        return reservationRepository.findById(reservationId)
                .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));
    }
}
