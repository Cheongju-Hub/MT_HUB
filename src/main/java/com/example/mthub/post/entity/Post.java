package com.example.mthub.post.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;

@Entity
@Table(name = "posts")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Post extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long postId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(nullable = false, length = 200)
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

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PostStatus status;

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

    public void close() {
        this.status = PostStatus.CLOSED;
    }

    public void complete() {
        this.status = PostStatus.COMPLETED;
    }

    public boolean isRecruiting() {
        return this.status == PostStatus.RECRUITING;
    }
}
