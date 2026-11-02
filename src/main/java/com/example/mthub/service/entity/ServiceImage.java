package com.example.mthub.service.entity;

import com.example.mthub.common.BaseEntity;
import jakarta.persistence.*;
import lombok.*;

/** 서비스 사진 한 장 — sortOrder 가 작을수록 앞이고 0번이 대표 사진 */
@Entity
@Table(name = "service_images")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class ServiceImage extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long imageId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "service_id", nullable = false)
    private HostService hostService;

    @Column(nullable = false, length = 500)
    private String url;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    public ServiceImage(HostService hostService, String url, int sortOrder) {
        this.hostService = hostService;
        this.url = url;
        this.sortOrder = sortOrder;
    }

    void changeOrder(int sortOrder) {
        this.sortOrder = sortOrder;
    }

    void changeUrl(String url) {
        this.url = url;
    }
}
