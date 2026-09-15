package com.example.mthub.wish.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.post.entity.Post;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "wishes")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Wish extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long wishId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    // ✅ service, post 중 정확히 하나만 채워짐 (찜 대상이 서비스인지 게시글인지)
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "service_id")
    private HostService service;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "post_id")
    private Post post;
}
