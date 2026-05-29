package com.example.mthub.quote.entity;

import com.example.mthub.common.BaseTimeEntity;
import com.example.mthub.post.entity.Post;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "quotes")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Quote extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long quoteId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "post_id", nullable = false)
    private Post post;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "host_id", nullable = false)
    private User host;

    @Column(nullable = false)
    private Integer price;

    @Column(nullable = false, columnDefinition = "TEXT")
    private String description;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private QuoteStatus status;

    public void update(Integer price, String description) {
        this.price = price;
        this.description = description;
    }

    public void accept() {
        this.status = QuoteStatus.ACCEPTED;
    }

    public void reject() {
        this.status = QuoteStatus.REJECTED;
    }
}
