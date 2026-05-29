package com.example.mthub.review.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.post.entity.Post;
import com.example.mthub.post.repository.PostRepository;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.review.dto.ReviewCreateRequest;
import com.example.mthub.review.dto.ReviewResponse;
import com.example.mthub.review.entity.Review;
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
    private final PostRepository postRepository;

    @Transactional
    public ReviewResponse createReview(Long guestId, ReviewCreateRequest request) {
        if (request.getReservationId() == null && request.getPostId() == null) {
            throw new CustomException(ErrorCode.INVALID_INPUT);
        }

        User guest = userRepository.findById(guestId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        User host = userRepository.findById(request.getHostId())
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        Reservation reservation = null;
        if (request.getReservationId() != null) {
            reservation = reservationRepository.findById(request.getReservationId())
                    .orElseThrow(() -> new CustomException(ErrorCode.RESERVATION_NOT_FOUND));
            reviewRepository.findByGuest_UserIdAndReservation_ReservationId(guestId, reservation.getReservationId())
                    .ifPresent(r -> { throw new CustomException(ErrorCode.REVIEW_ALREADY_EXISTS); });
        }

        Post post = null;
        if (request.getPostId() != null) {
            post = postRepository.findById(request.getPostId())
                    .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));
            reviewRepository.findByGuest_UserIdAndPost_PostId(guestId, post.getPostId())
                    .ifPresent(r -> { throw new CustomException(ErrorCode.REVIEW_ALREADY_EXISTS); });
        }

        Review review = Review.builder()
                .guest(guest)
                .host(host)
                .reservation(reservation)
                .post(post)
                .rating(request.getRating())
                .content(request.getContent())
                .build();

        return new ReviewResponse(reviewRepository.save(review));
    }

    public List<ReviewResponse> getReviewsByHost(Long hostId) {
        return reviewRepository.findByHost_UserId(hostId).stream()
                .map(ReviewResponse::new)
                .toList();
    }
}
