package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.PriceBasis;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

// ✅ 서비스 하나가 사용자가 말한 조건(키워드)을 얼마나 만족하는지 — "5개 중 4개 일치(80%)"와 어떤 키워드가 맞고 빠졌는지
// 사용자가 말한 조건만 센다: 유형, 지역, 일정, 인원, 예산, 시설 키워드 각각이 하나의 키워드
public final class KeywordEvaluator {

    private KeywordEvaluator() {
    }

    public record Result(List<String> matched, List<String> missed) {

        /** 일치율(0~100). 말한 조건이 하나도 없으면 null */
        public Integer percent() {
            int total = matched.size() + missed.size();
            return total == 0 ? null : (int) Math.round(100.0 * matched.size() / total);
        }
    }

    /**
     * @param best           이 서비스에서 추천하는 옵션 (없으면 인원/예산은 판단하지 않음)
     * @param estimatedTotal 이번 요청 조건으로 환산한 예상 총액
     * @param regionMatched  서비스 지역이 요청 지역과 같은지
     */
    public static Result evaluate(HostService hs, ServiceOption best, ParsedCriteria c,
                                  Integer estimatedTotal, boolean regionMatched) {
        List<String> matched = new ArrayList<>();
        List<String> missed = new ArrayList<>();

        // 유형 — 지정했다면 search() 에서 같은 유형만 통과시킨 상태라 항상 일치
        if (c.category() != null) {
            matched.add(c.category().getLabel());
        } else if (c.categoryGroup() != null) {
            matched.add(c.categoryGroup().getLabel());
        }

        if (c.region() != null && !c.region().isBlank()) {
            (regionMatched ? matched : missed).add(c.region().trim());
        }

        // 일정 — 이용 불가인 서비스는 이미 제외했으므로 여기까지 왔다면 그 기간에 이용 가능
        if (c.startDate() != null) {
            matched.add(dateLabel(c.startDate(), c.endDate()) + " 이용 가능");
        }

        if (c.headcount() != null && best != null) {
            addHeadcount(hs, best, c.headcount(), matched, missed);
        }

        if (c.budgetMax() != null && estimatedTotal != null) {
            if (estimatedTotal <= c.budgetMax()) {
                matched.add("예산 이내");
            } else {
                missed.add("예산 초과");
            }
        }

        if (c.amenities() != null && !c.amenities().isEmpty()) {
            String text = searchableText(hs);
            for (String amenity : c.amenities()) {
                if (amenity == null || amenity.isBlank()) continue;
                (AmenityMatcher.matches(amenity, text) ? matched : missed).add(amenity.trim());
            }
        }
        return new Result(matched, missed);
    }

    /** 서비스 제목, 소개, 옵션 이름/설명을 합친 검색용 글 — 시설 키워드가 어디에 적혀 있든 찾도록 */
    static String searchableText(HostService hs) {
        StringBuilder sb = new StringBuilder();
        append(sb, hs.getTitle());
        append(sb, hs.getDescription());
        if (hs.getOptions() != null) {
            for (ServiceOption option : hs.getOptions()) {
                append(sb, option.getName());
                append(sb, option.getDescription());
                if (option.getAmenities() != null) {
                    option.getAmenities().forEach(a -> append(sb, a)); // 호스트가 입력한 편의시설도 키워드 찾기에 쓴다
                }
            }
        }
        return sb.toString();
    }

    private static void append(StringBuilder sb, String text) {
        if (text != null) sb.append(text).append(' ');
    }

    private static void addHeadcount(HostService hs, ServiceOption best, int headcount,
                                     List<String> matched, List<String> missed) {
        int capacity = best.getCapacity() == null ? 0 : best.getCapacity();
        if (capacity >= headcount) {
            matched.add(headcount + "명 수용");
            return;
        }
        boolean scalable = hs.getCategory() != null && hs.getCategory().getPriceBasis().scalesWithCapacity();
        if (scalable && capacity > 0) {
            // 객실/차량은 여러 개 잡아서 인원을 맞출 수 있다
            long units = (headcount + capacity - 1L) / capacity;
            String noun = hs.getCategory().getPriceBasis() == PriceBasis.PER_VEHICLE_PER_DAY ? "차량" : "객실";
            matched.add(headcount + "명 수용 (" + noun + " " + units + "개)");
        } else {
            missed.add(headcount + "명 수용");
        }
    }

    private static String dateLabel(LocalDate start, LocalDate end) {
        String from = start.getMonthValue() + "/" + start.getDayOfMonth();
        if (end == null || !end.isAfter(start)) return from;
        return from + "~" + end.getMonthValue() + "/" + end.getDayOfMonth();
    }
}
