package com.example.mthub.payment.repository;

import com.example.mthub.payment.entity.PayStatus;
import com.example.mthub.payment.entity.Payment;
import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Optional;

public interface PaymentRepository extends JpaRepository<Payment, Long> {

    Optional<Payment> findFirstByReservation_ReservationIdAndStatusOrderByPaymentIdDesc(Long reservationId, PayStatus status);

    // ✅ 승인 단계에서 같은 주문이 동시에 두 번 들어와도(네트워크 재시도 등) 한 번만 승인되도록 행을 잠그고 조회
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT p FROM Payment p WHERE p.orderId = :orderId")
    Optional<Payment> findByOrderIdForUpdate(@Param("orderId") String orderId);
}
