package com.example.mthub.service.entity;

import com.example.mthub.common.BaseEntity;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.BatchSize;

import java.util.ArrayList;
import java.util.List;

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

    // 기준 인원 — 이 인원까지는 기본 가격이고, capacity(최대 인원)까지 받을 수 있다는 안내용 (없으면 null)
    @Column(name = "base_capacity")
    private Integer baseCapacity;

    // 편의시설 — 호스트가 자유롭게 입력 (예: 바비큐, 주차, 와이파이), 입력한 순서 그대로
    @Builder.Default
    @ElementCollection
    @CollectionTable(name = "option_amenities", joinColumns = @JoinColumn(name = "option_id"))
    @OrderColumn(name = "sort_order")
    @Column(name = "amenity", nullable = false, length = 50)
    @BatchSize(size = 50)
    private List<String> amenities = new ArrayList<>();

    public void update(String name, String description, Integer price, Integer capacity,
                       Integer baseCapacity, List<String> amenities) {
        this.name = name;
        this.description = description;
        this.price = price;
        this.capacity = capacity;
        this.baseCapacity = baseCapacity;
        this.amenities.clear();
        this.amenities.addAll(amenities);
    }

    // 옵션 사진 — sortOrder 순, 0번이 대표 사진
    @Builder.Default
    @OneToMany(mappedBy = "serviceOption", cascade = CascadeType.ALL, orphanRemoval = true)
    @OrderBy("sortOrder ASC, imageId ASC")
    @BatchSize(size = 50)
    private List<OptionImage> images = new ArrayList<>();

    /** 대표 사진 주소 (사진이 없으면 null) */
    public String getImageUrl() {
        return images.isEmpty() ? null : images.get(0).getUrl();
    }

    public OptionImage addImage(String url) {
        int next = images.isEmpty() ? 0 : images.get(images.size() - 1).getSortOrder() + 1;
        OptionImage image = new OptionImage(this, url, next);
        images.add(image);
        return image;
    }

    /** 대표 사진을 새 사진으로 바꾼다. 바뀐 이전 사진의 주소를 돌려준다(없었으면 null) — 나머지 사진은 그대로 */
    public String replaceCoverImage(String url) {
        if (images.isEmpty()) {
            addImage(url);
            return null;
        }
        OptionImage cover = images.get(0);
        String previous = cover.getUrl();
        cover.changeUrl(url);
        return previous;
    }

    public OptionImage findImage(Long imageId) {
        return images.stream().filter(i -> imageId.equals(i.getImageId())).findFirst().orElse(null);
    }

    public void removeImage(OptionImage image) {
        images.remove(image);
        renumberImages();
    }

    /** 현재 사진 전부를 주어진 순서로 다시 나열한다. 사진 번호 목록이 현재 사진과 정확히 같지 않으면 false */
    public boolean reorderImages(List<Long> orderedIds) {
        if (orderedIds == null || orderedIds.size() != images.size()
                || orderedIds.stream().distinct().count() != orderedIds.size()) {
            return false;
        }
        List<OptionImage> sorted = new ArrayList<>();
        for (Long id : orderedIds) {
            OptionImage image = findImage(id);
            if (image == null) return false;
            sorted.add(image);
        }
        images.clear();
        images.addAll(sorted);
        renumberImages();
        return true;
    }

    private void renumberImages() {
        for (int i = 0; i < images.size(); i++) {
            images.get(i).changeOrder(i);
        }
    }
}
