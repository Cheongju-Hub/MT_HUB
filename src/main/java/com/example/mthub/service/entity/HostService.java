package com.example.mthub.service.entity;

import com.example.mthub.common.BaseTimeEntity;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

import java.util.ArrayList;
import java.util.List;

@Entity
@Table(name = "host_services")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class HostService extends BaseTimeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long serviceId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "host_id", nullable = false)
    private User host;

    @Column(nullable = false, length = 200)
    private String title;

    @Column(columnDefinition = "TEXT")
    private String description;

    @Column(length = 100)
    private String region;

    @Enumerated(EnumType.STRING)
    @Column(length = 50)
    private PostCategory category;

    @Column(name = "image_url", length = 500)
    private String imageUrl;

    @Builder.Default
    @OneToMany(mappedBy = "hostService", cascade = CascadeType.ALL, orphanRemoval = true)
    private List<ServiceOption> options = new ArrayList<>();

    public void update(String title, String description, String region, PostCategory category) {
        this.title = title;
        this.description = description;
        this.region = region;
        this.category = category;
    }

    public void updateImage(String imageUrl) {
        this.imageUrl = imageUrl;
    }
}
