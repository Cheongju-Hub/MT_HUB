package com.example.mthub.review.repository;

import com.example.mthub.review.entity.Review;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.Optional;

public interface ReviewRepository extends JpaRepository<Review, Long> {
    List<Review> findByHost_UserId(Long hostId);

    List<Review> findByHost_UserId(Long hostId, Sort sort);

    long countByHost_UserId(Long hostId);
    List<Review> findByGuest_UserId(Long guestId);

    @Query("SELECT AVG(r.rating) FROM Review r WHERE r.host.userId = :hostId")
    Double findAverageRatingByHostId(Long hostId);
    Optional<Review> findByGuest_UserIdAndReservation_ReservationId(Long guestId, Long reservationId);
}
