package com.example.mthub.service.dto;

import com.example.mthub.post.entity.PostCategory;

import java.time.LocalDate;
import java.util.List;

/**
 * 옵션 상세 페이지용 응답 — 옵션 정보, 옵션이 속한 서비스 요약, 이미 예약된 날짜, 같은 서비스의 다른 옵션을 한 번에 준다.
 */
public record ServiceOptionDetailResponse(
        Long optionId,
        String name,
        String description,
        Integer price,
        String priceUnit,          // 가격이 무엇의 가격인지 ("1박", "1대", "1인", "1일") — 카테고리마다 정해져 있다
        Integer capacity,          // 최대 인원
        Integer baseCapacity,      // 기준 인원 (없으면 null)
        List<String> amenities,    // 편의시설 (없으면 빈 배열)
        String imageUrl,           // 대표 사진
        List<ImageResponse> images,
        ServiceSummary service,
        List<BookedPeriod> bookedPeriods,
        List<OtherOption> otherOptions
) {

    public record ServiceSummary(
            Long serviceId,
            String title,
            String description,
            String region,
            PostCategory category,
            String categoryLabel,
            String imageUrl,
            List<ImageResponse> images,
            Long hostId,
            String hostName,
            Double averageRating,
            long reviewCount
    ) {
    }

    /** 이 옵션이 이미 예약되어 있는 기간 — 시작일과 마지막으로 점유하는 날(포함)이다. 숙박은 퇴실일을 점유하지 않는다 */
    public record BookedPeriod(LocalDate startDate, LocalDate endDate) {
    }

    /** 같은 서비스의 다른 옵션 (상세 페이지에서 옵션을 바꿔 볼 수 있게) */
    public record OtherOption(Long optionId, String name, Integer price, Integer capacity, String imageUrl) {
    }
}
