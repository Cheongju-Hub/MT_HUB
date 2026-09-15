package com.example.mthub.service.entity;

import com.example.mthub.common.BaseEntity;
import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "service_options")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class ServiceOption extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long optionId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "service_id", nullable = false)
    private HostService hostService;

    @Column(nullable = false, length = 100)
    private String name;

    @Column(columnDefinition = "TEXT")
    private String description;

    @Column(nullable = false)
    private Integer price;

    // ✅ 수용 인원 — 같은 서비스 안에서도 옵션(작은방/큰방, 소형/대형버스 등)마다 다름
    @Column(nullable = false)
    private Integer capacity;

    @Column(name = "image_url", length = 500)
    private String imageUrl;

    public void updateImage(String imageUrl) {
        this.imageUrl = imageUrl;
    }
}
