package com.example.mthub.keyword.repository;

import com.example.mthub.keyword.entity.KeywordAlert;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;

public interface KeywordAlertRepository extends JpaRepository<KeywordAlert, Long> {

    List<KeywordAlert> findByUser_UserIdOrderByCreatedAtDesc(Long userId);

    /** 새 요청글과 비교할 전체 키워드 — 사용자까지 한 번에 가져온다 */
    @Query("SELECT k FROM KeywordAlert k JOIN FETCH k.user")
    List<KeywordAlert> findAllWithUser();
}
