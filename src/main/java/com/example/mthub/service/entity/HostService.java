package com.example.mthub.service.entity;

import com.example.mthub.common.BaseTimeEntity;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.BatchSize;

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

    @Builder.Default
    @OneToMany(mappedBy = "hostService", cascade = CascadeType.ALL, orphanRemoval = true)
    @BatchSize(size = 50)
    private List<ServiceOption> options = new ArrayList<>();

    // 서비스 사진 — sortOrder 순, 0번이 대표 사진
    @Builder.Default
    @OneToMany(mappedBy = "hostService", cascade = CascadeType.ALL, orphanRemoval = true)
    @OrderBy("sortOrder ASC, imageId ASC")
    @BatchSize(size = 50)
    private List<ServiceImage> images = new ArrayList<>();

    public void update(String title, String description, String region, PostCategory category) {
        this.title = title;
        this.description = description;
        this.region = region;
        this.category = category;
    }

    /** 대표 사진 주소 (사진이 없으면 null) — 목록/추천 카드가 쓰던 imageUrl 과 같은 의미 */
    public String getImageUrl() {
        return images.isEmpty() ? null : images.get(0).getUrl();
    }

    public ServiceImage addImage(String url) {
        int next = images.isEmpty() ? 0 : images.get(images.size() - 1).getSortOrder() + 1;
        ServiceImage image = new ServiceImage(this, url, next);
        images.add(image);
        return image;
    }

    /** 대표 사진을 새 사진으로 바꾼다. 바뀐 이전 사진의 주소를 돌려준다(없었으면 null) — 나머지 사진은 그대로 */
    public String replaceCoverImage(String url) {
        if (images.isEmpty()) {
            addImage(url);
            return null;
        }
        ServiceImage cover = images.get(0);
        String previous = cover.getUrl();
        cover.changeUrl(url);
        return previous;
    }

    public ServiceImage findImage(Long imageId) {
        return images.stream().filter(i -> imageId.equals(i.getImageId())).findFirst().orElse(null);
    }

    public void removeImage(ServiceImage image) {
        images.remove(image);
        renumberImages();
    }

    /** 현재 사진 전부를 주어진 순서로 다시 나열한다. 사진 번호 목록이 현재 사진과 정확히 같지 않으면 false */
    public boolean reorderImages(List<Long> orderedIds) {
        if (orderedIds == null || orderedIds.size() != images.size()
                || orderedIds.stream().distinct().count() != orderedIds.size()) {
            return false;
        }
        List<ServiceImage> sorted = new ArrayList<>();
        for (Long id : orderedIds) {
            ServiceImage image = findImage(id);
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
