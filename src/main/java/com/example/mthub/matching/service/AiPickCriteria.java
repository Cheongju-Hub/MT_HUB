package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

// ✅ AI 픽 요청의 conditions(프론트 요청서 입력값)를 매칭용 조건(ParsedCriteria)으로 바꾼다
// - GPT 파싱을 못 쓰는 환경(키 없음, 장애)에서는 이 값만으로 매칭하고, GPT 결과가 있으면 비어 있는 항목을 채우는 데 쓴다
// - conditions 키: date(체크인/이용 날짜), nights("1박"/"2박"/"3박 이상"), people, region, bbq, amenities, budget(만원)
public final class AiPickCriteria {

    private static final Pattern DIGITS = Pattern.compile("(\\d+)");
    private static final int MAN_WON = 10_000;

    private AiPickCriteria() {
    }

    public static ParsedCriteria fromConditions(PostCategory category, Map<String, Object> conditions) {
        Map<String, Object> c = conditions == null ? Map.of() : conditions;

        LocalDate start = toDate(c.get("date"));
        LocalDate end = null;
        int nights = 1;
        if (start != null) {
            Integer n = firstNumber(c.get("nights"));
            if (n != null && n > 0) {
                nights = n;
                end = start.plusDays(n); // "1박"이면 시작일 + 1일 (GPT 프롬프트와 같은 규칙)
            }
        }

        Integer headcount = toInt(c.get("people"));

        List<String> amenities = new ArrayList<>();
        if (c.get("amenities") instanceof List<?> list) {
            list.forEach(a -> {
                if (a != null && !String.valueOf(a).isBlank()) amenities.add(String.valueOf(a));
            });
        }
        if (Boolean.TRUE.equals(c.get("bbq")) && !amenities.contains("바베큐")) {
            amenities.add("바베큐");
        }

        return new ParsedCriteria(
                toRegion(c.get("region")), start, end, headcount,
                null, toTotalBudget(category, toInt(c.get("budget")), nights, headcount),
                category, null, amenities);
    }

    /** GPT 파싱 결과를 기준으로, 비어 있는 항목만 요청서 값으로 채운다. 카테고리는 사용자가 고른 값이 우선 */
    public static ParsedCriteria merge(ParsedCriteria parsed, PostCategory category, Map<String, Object> conditions) {
        ParsedCriteria fallback = fromConditions(category, conditions);
        if (parsed == null) return fallback;

        PostCategory mergedCategory = category != null ? category : parsed.category();
        // 사용자가 구체 카테고리를 골랐다면 GPT 가 뽑은 그룹("숙소" 등)은 쓰지 않는다
        CategoryGroup mergedGroup = mergedCategory != null ? null : parsed.categoryGroup();
        boolean hasParsedDate = parsed.startDate() != null;

        return new ParsedCriteria(
                parsed.region() != null ? parsed.region() : fallback.region(),
                hasParsedDate ? parsed.startDate() : fallback.startDate(),
                hasParsedDate ? parsed.endDate() : fallback.endDate(),
                parsed.headcount() != null ? parsed.headcount() : fallback.headcount(),
                parsed.budgetMin(),
                parsed.budgetMax() != null ? parsed.budgetMax() : fallback.budgetMax(),
                mergedCategory, mergedGroup,
                parsed.amenities() != null && !parsed.amenities().isEmpty() ? parsed.amenities() : fallback.amenities());
    }

    // 요청서의 예산 기준은 카테고리마다 다르다 — 펜션은 1박 총액, 식당은 1인 기준, 나머지는 총액 (모두 만원 단위)
    // 매칭의 예상 총액과 비교할 수 있도록 총액(원)으로 환산한다
    private static Integer toTotalBudget(PostCategory category, Integer manWon, int nights, Integer headcount) {
        if (manWon == null) return null;
        long won = (long) manWon * MAN_WON;
        if (category == PostCategory.PENSION) {
            won *= nights;
        } else if (category == PostCategory.RESTAURANT) {
            won *= (headcount == null ? 1 : Math.max(1, headcount));
        }
        return (int) Math.min(won, Integer.MAX_VALUE);
    }

    // "청주·충북 근교", "충남·대전" 같은 선택지를 그대로 넘긴다 (지역 매칭이 ·|,/ 로 나눠서 비교). "전국 어디든"은 지역 조건 없음
    private static String toRegion(Object value) {
        if (value == null) return null;
        String region = String.valueOf(value).trim();
        return region.isBlank() || region.contains("전국") ? null : region;
    }

    private static LocalDate toDate(Object value) {
        if (value == null) return null;
        String text = String.valueOf(value).trim();
        if (text.length() < 10) return null;
        try {
            return LocalDate.parse(text.substring(0, 10));
        } catch (Exception e) {
            return null;
        }
    }

    private static Integer toInt(Object value) {
        if (value instanceof Number n) return n.intValue();
        if (value == null) return null;
        return firstNumber(value);
    }

    private static Integer firstNumber(Object value) {
        if (value instanceof Number n) return n.intValue();
        if (value == null) return null;
        Matcher m = DIGITS.matcher(String.valueOf(value));
        return m.find() ? Integer.valueOf(m.group(1)) : null;
    }
}
