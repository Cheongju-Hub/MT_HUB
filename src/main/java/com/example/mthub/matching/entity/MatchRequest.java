package com.example.mthub.matching.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;

// ✅ 추천매칭 요청 1건 — 자유 텍스트 조건 + GPT가 파싱한 구조화 조건을 함께 보관
// (같은 조건으로 "선택한 호스트에게 알림 보내기"를 처리할 때 재조회용으로도 씀)
@Entity
@Table(name = "match_requests")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class MatchRequest extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long matchRequestId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "guest_id", nullable = false)
    private User guest;

    @Column(nullable = false, columnDefinition = "TEXT")
    private String query;

    @Column(length = 100)
    private String region;

    @Column(name = "start_date")
    private LocalDate startDate;

    @Column(name = "end_date")
    private LocalDate endDate;

    private Integer headcount;

    @Column(name = "budget_min")
    private Integer budgetMin;

    @Column(name = "budget_max")
    private Integer budgetMax;

    @Enumerated(EnumType.STRING)
    @Column(length = 50)
    private PostCategory category;

    @Enumerated(EnumType.STRING)
    @Column(name = "category_group", length = 50)
    private CategoryGroup categoryGroup;

    // ✅ 쉼표로 join된 키워드 목록 (예: "바베큐,노래방,주차") — 별도 테이블 두기엔 과함
    @Column(length = 500)
    private String amenities;
}
