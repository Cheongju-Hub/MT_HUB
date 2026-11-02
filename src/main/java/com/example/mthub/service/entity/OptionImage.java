package com.example.mthub.service.entity;

import com.example.mthub.common.BaseEntity;
import jakarta.persistence.*;
import lombok.*;

/** 옵션 사진 한 장 — sortOrder 가 작을수록 앞이고 0번이 대표 사진 */
@Entity
@Table(name = "option_images")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
public class OptionImage extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long imageId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "option_id", nullable = false)
    private ServiceOption serviceOption;

    @Column(nullable = false, length = 500)
    private String url;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    public OptionImage(ServiceOption serviceOption, String url, int sortOrder) {
        this.serviceOption = serviceOption;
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
