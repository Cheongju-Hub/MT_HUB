package com.example.mthub.review.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.review.dto.ReviewCreateRequest;
import com.example.mthub.review.dto.ReviewResponse;
import com.example.mthub.review.entity.Review;
import com.example.mthub.review.entity.ReviewSort;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ReviewService {

    private final ReviewRepository reviewRepository;
    private final UserRepository userRepository;
    private final ReservationRepository reservationRepository;
    private final NotificationService notificationService;
    private final HostServiceRepository hostServiceRepository;

    @Transactional
    public ReviewResponse createReview(Long guestId, ReviewCreateRequest request) {
        User guest = userRepository.findById(guestId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        Reservation reservation = reservationRepository.findById(request.getReservationId())
                .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));

        // ✅ 예약 소유자만 리뷰 작성 가능 — 클라이언트가 임의의 예약 ID로 리뷰를 남기는 것 방지
        if (!reservation.getGuest().getUserId().equals(guestId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        // ✅ 예약이 확정된 뒤에만 작성 가능 (즉시예약 호스트 확정 / 견적수락 둘 다 CONFIRMED)
        if (reservation.getReservationStatus() != ReservationStatus.CONFIRMED) {
            throw new CustomException(ErrorCode.RESERVATION_NOT_CONFIRMED);
        }
        reviewRepository.findByGuest_UserIdAndReservation_ReservationId(guestId, reservation.getReservationId())
                .ifPresent(r -> { throw new CustomException(ErrorCode.REVIEW_ALREADY_EXISTS); });

        // ✅ 호스트는 예약에서 파생 — 클라이언트가 지정할 수 없음
        User host = userRepository.findById(reservation.getHostUserId())
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        Review review = Review.builder()
                .guest(guest)
                .host(host)
                .reservation(reservation)
                .rating(request.getRating())
                .content(request.getContent())
                .build();

        Review saved = reviewRepository.save(review);

        // 호스트에게 리뷰가 달렸음을 알린다 (알림 수신을 꺼둔 호스트에게는 가지 않음)
        // 서비스 상세로 이동할 수 있게 서비스 번호를 담는다 (견적 수락으로 생긴 예약은 서비스가 없어서 이동 대상 없음)
        Long serviceId = reservation.getServiceOption() != null
                ? reservation.getServiceOption().getHostService().getServiceId() : null;
        notificationService.send(host, NotificationType.REVIEW_RECEIVED,
                guest.getName() + "님이 '" + reservation.getServiceTitle() + " · " + reservation.getItemTitle()
                        + "'에 별점 " + request.getRating() + "점 리뷰를 남겼어요",
                serviceId == null ? null : NotificationTarget.SERVICE, serviceId);

        return new ReviewResponse(saved);
    }

    public List<ReviewResponse> getReviewsByHost(Long hostId, ReviewSort sort) {
        return reviewRepository.findByHost_UserId(hostId, sort.toSort()).stream()
                .map(ReviewResponse::new)
                .toList();
    }

    /** 한 서비스의 리뷰만 — 호스트가 서비스를 여러 개 운영해도 다른 서비스의 리뷰가 섞이지 않는다 */
    public List<ReviewResponse> getReviewsByService(Long serviceId, ReviewSort sort) {
        if (!hostServiceRepository.existsById(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_NOT_FOUND);
        }
        return reviewRepository.findByReservation_ServiceOption_HostService_ServiceId(serviceId, sort.toSort()).stream()
                .map(ReviewResponse::new)
                .toList();
    }

    public List<ReviewResponse> getMyReviews(Long guestId) {
        return reviewRepository.findByGuest_UserId(guestId).stream()
                .map(ReviewResponse::new)
                .toList();
    }
}
