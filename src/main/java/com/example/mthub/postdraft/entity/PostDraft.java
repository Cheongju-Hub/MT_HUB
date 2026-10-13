package com.example.mthub.postdraft.entity;

import com.example.mthub.common.BaseTimeEntity;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;

@Entity
@Table(name = "post_drafts")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class PostDraft extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long draftId;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false, unique = true)
    private User user;

    @Column(length = 200)
    private String title;

    @Column(columnDefinition = "TEXT")
    private String content;

    @Column(length = 100)
    private String region;

    @Column(name = "start_date")
    private LocalDate startDate;

    @Column(name = "end_date")
    private LocalDate endDate;

    @Column(name = "people_count")
    private Integer headcount;

    private Integer budget;

    @Enumerated(EnumType.STRING)
    @Column(length = 50)
    private PostCategory category;

    public void update(String title, String content, String region,
                        LocalDate startDate, LocalDate endDate,
                        Integer headcount, Integer budget, PostCategory category) {
        this.title = title;
        this.content = content;
        this.region = region;
        this.startDate = startDate;
        this.endDate = endDate;
        this.headcount = headcount;
        this.budget = budget;
        this.category = category;
    }
}
