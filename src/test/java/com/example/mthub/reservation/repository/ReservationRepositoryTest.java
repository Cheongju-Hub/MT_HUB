package com.example.mthub.reservation.repository;

import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.user.entity.User;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

// ✅ 추천 매칭의 날짜 필터가 쓰는 쿼리를 실제 DB에서 검증 — 테스트가 끝나면 롤백되어 데이터가 남지 않음
@SpringBootTest
@Transactional
class ReservationRepositoryTest {

    @Autowired private ReservationRepository reservationRepository;
    @Autowired private EntityManager em;

    private static LocalDate d(int day) {
        return LocalDate.of(2026, 10, day);
    }

    private User user(String email) {
        User u = User.builder().email(email).password("x").name("테스트").notificationsEnabled(true).provider("LOCAL").build();
        em.persist(u);
        return u;
    }

    private Reservation reserve(User guest, ServiceOption option, LocalDate start, LocalDate end, ReservationStatus status) {
        Reservation r = Reservation.builder()
                .guest(guest).serviceOption(option).startDate(start).endDate(end).headcount(5)
                .reservationStatus(status).paymentStatus(PaymentStatus.PENDING).build();
        em.persist(r);
        return r;
    }

    @Test
    void findActiveOverlapping_returnsOnlyPendingOrConfirmedReservationsInTheRange() {
        User host = user("repo-host@test.com");
        User guest = user("repo-guest@test.com");
        HostService hs = HostService.builder().host(host).title("repo 테스트").category(PostCategory.PENSION).build();
        em.persist(hs);
        ServiceOption option = ServiceOption.builder().hostService(hs).name("옵션").price(100_000).capacity(10).build();
        em.persist(option);
        ServiceOption other = ServiceOption.builder().hostService(hs).name("다른 옵션").price(100_000).capacity(10).build();
        em.persist(other);

        Reservation pending = reserve(guest, option, d(16), d(18), ReservationStatus.PENDING);
        Reservation confirmed = reserve(guest, option, d(10), d(15), ReservationStatus.CONFIRMED);
        reserve(guest, option, d(16), d(18), ReservationStatus.CANCELLED);     // 취소는 제외
        reserve(guest, option, d(25), d(27), ReservationStatus.CONFIRMED);     // 기간 밖
        reserve(guest, other, d(16), d(18), ReservationStatus.CONFIRMED);      // 다른 옵션
        em.flush();
        em.clear();

        List<Reservation> found = reservationRepository.findActiveOverlapping(
                List.of(option.getOptionId()),
                List.of(ReservationStatus.PENDING, ReservationStatus.CONFIRMED),
                d(15), d(17));

        // 15일에 끝나는 확정 예약도 후보에 들어옴 — 퇴실일 처리는 DateAvailability 가 정확히 판정
        assertThat(found).extracting(Reservation::getReservationId)
                .containsExactlyInAnyOrder(pending.getReservationId(), confirmed.getReservationId());
    }
}
