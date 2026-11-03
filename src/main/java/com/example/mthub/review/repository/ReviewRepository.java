package com.example.mthub.review.repository;

import com.example.mthub.review.entity.Review;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.Optional;

public interface ReviewRepository extends JpaRepository<Review, Long> {
    List<Review> findByHost_UserId(Long hostId);

    // 호스트의 리뷰 전체 (서비스가 여러 개면 모든 서비스의 리뷰가 섞인다)
    @EntityGraph(attributePaths = {"guest", "host", "reservation", "reservation.serviceOption", "reservation.serviceOption.hostService"})
    List<Review> findByHost_UserId(Long hostId, Sort sort);

    // 한 서비스의 리뷰만 — 즉시 예약(옵션)으로 쓴 서비스의 리뷰이고, 견적으로 생긴 예약의 리뷰는 서비스가 없어 들어 있지 않다
    @EntityGraph(attributePaths = {"guest", "host", "reservation", "reservation.serviceOption", "reservation.serviceOption.hostService"})
    List<Review> findByReservation_ServiceOption_HostService_ServiceId(Long serviceId, Sort sort);

    long countByHost_UserId(Long hostId);
    List<Review> findByGuest_UserId(Long guestId);

    @Query("SELECT AVG(r.rating) FROM Review r WHERE r.host.userId = :hostId")
    Double findAverageRatingByHostId(Long hostId);
    Optional<Review> findByGuest_UserIdAndReservation_ReservationId(Long guestId, Long reservationId);
}
