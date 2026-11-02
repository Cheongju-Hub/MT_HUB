package com.example.mthub.reservation.repository;

import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDate;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {
    List<Reservation> findByGuest_UserId(Long guestId);

    // 아직 끝나지 않은(오늘 이후까지 이어지는) 대기/확정 예약 — 옵션 가격이나 인원을 바꿔도 되는지 확인할 때 쓴다
    @Query("SELECT r FROM Reservation r WHERE r.serviceOption.optionId = :optionId "
            + "AND r.reservationStatus IN :statuses "
            + "AND (r.startDate IS NULL OR COALESCE(r.endDate, r.startDate) >= :today)")
    List<Reservation> findUpcomingByOption(@Param("optionId") Long optionId,
                                           @Param("statuses") Collection<ReservationStatus> statuses,
                                           @Param("today") LocalDate today);

    // 취소(환불)가 동시에 두 번 들어와도 한 번만 처리되도록 행을 잠그고 조회
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT r FROM Reservation r WHERE r.reservationId = :reservationId")
    Optional<Reservation> findByIdForUpdate(@Param("reservationId") Long reservationId);

    boolean existsByServiceOption_HostService_ServiceId(Long serviceId);

    // ✅ 즉시예약(ServiceOption)과 견적수락(Quote) 두 경로 모두에서 호스트인 예약을 조회
    // ⚠ 경로 표현식(r.serviceOption.hostService...)은 INNER JOIN 이 되어 option 과 quote 가 둘 다 있는 행만 남는다.
    //    예약은 둘 중 하나만 가지므로(XOR) 항상 빈 목록이 되었다 — 명시적 LEFT JOIN 으로 각 경로를 따로 본다
    @Query("SELECT r FROM Reservation r "
            + "LEFT JOIN r.serviceOption o LEFT JOIN o.hostService hs LEFT JOIN hs.host optionHost "
            + "LEFT JOIN r.quote q LEFT JOIN q.host quoteHost "
            + "WHERE optionHost.userId = :hostId OR quoteHost.userId = :hostId")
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
