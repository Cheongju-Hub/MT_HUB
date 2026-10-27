package com.example.mthub.keyword.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

/** 새 견적 요청글 키워드 알림 — 이 키워드가 들어 있는 새 요청글이 올라오면 user 에게 알림을 보낸다 */
@Entity
@Table(name = "keyword_alerts")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class KeywordAlert extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long alertId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(nullable = false, length = 30)
    private String keyword;
}
