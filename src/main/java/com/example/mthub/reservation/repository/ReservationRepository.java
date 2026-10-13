package com.example.mthub.reservation.repository;

import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.Collection;
import java.util.List;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {
    List<Reservation> findByGuest_UserId(Long guestId);

    boolean existsByServiceOption_HostService_ServiceId(Long serviceId);

    // ✅ 즉시예약(ServiceOption)과 견적수락(Quote) 두 경로 모두에서 호스트인 예약을 조회
    @Query("SELECT r FROM Reservation r WHERE "
            + "(r.serviceOption IS NOT NULL AND r.serviceOption.hostService.host.userId = :hostId) OR "
            + "(r.quote IS NOT NULL AND r.quote.host.userId = :hostId)")
    List<Reservation> findAllByHostUserId(@Param("hostId") Long hostId);

    // ✅ 주어진 옵션들 중 [from, to] 날짜와 겹칠 수 있는 진행 중(대기/확정) 예약 후보 — 정확한 겹침 판정은 카테고리별 규칙으로 호출부에서 다시 함
    @Query("SELECT r FROM Reservation r JOIN FETCH r.serviceOption o WHERE o.optionId IN :optionIds "
            + "AND r.reservationStatus IN :statuses AND r.startDate IS NOT NULL "
            + "AND r.startDate <= :to AND COALESCE(r.endDate, r.startDate) >= :from")
    List<Reservation> findActiveOverlapping(@Param("optionIds") Collection<Long> optionIds,
                                            @Param("statuses") Collection<ReservationStatus> statuses,
                                            @Param("from") LocalDate from,
                                            @Param("to") LocalDate to);
}
