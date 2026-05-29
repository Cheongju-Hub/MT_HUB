package com.example.mthub.reservation.repository;

import com.example.mthub.reservation.entity.Reservation;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface ReservationRepository extends JpaRepository<Reservation, Long> {
    List<Reservation> findByGuest_UserId(Long guestId);

    boolean existsByServiceOption_HostService_ServiceId(Long serviceId);
}
