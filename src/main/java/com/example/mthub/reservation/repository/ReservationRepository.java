package com.example.mthub.reservation.repository;

import com.example.mthub.reservation.entity.Reservation;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {
    List<Reservation> findByGuest_UserId(Long guestId);

    boolean existsByServiceOption_HostService_ServiceId(Long serviceId);

    // ✅ 즉시예약(ServiceOption)과 견적수락(Quote) 두 경로 모두에서 호스트인 예약을 조회
    @Query("SELECT r FROM Reservation r WHERE "
            + "(r.serviceOption IS NOT NULL AND r.serviceOption.hostService.host.userId = :hostId) OR "
            + "(r.quote IS NOT NULL AND r.quote.host.userId = :hostId)")
    List<Reservation> findAllByHostUserId(@Param("hostId") Long hostId);
}
