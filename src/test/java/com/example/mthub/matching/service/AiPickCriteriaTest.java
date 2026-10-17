package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

class AiPickCriteriaTest {

    private static final LocalDate DATE = LocalDate.of(2026, 10, 15);

    @Test
    void 펜션_조건은_날짜_박수_인원_1박_총액_예산으로_바뀐다() {
        ParsedCriteria c = AiPickCriteria.fromConditions(PostCategory.PENSION, Map.of(
                "date", "2026-10-15T00:00:00.000", "nights", "2박", "people", 20,
                "budget", 100, "region", "청주·충북 근교", "bbq", true, "amenities", List.of("노래방")));

        assertThat(c.startDate()).isEqualTo(DATE);
        assertThat(c.endDate()).isEqualTo(DATE.plusDays(2));
        assertThat(c.headcount()).isEqualTo(20);
        // 1박 총액 100만원 x 2박 = 총 200만원
        assertThat(c.budgetMax()).isEqualTo(2_000_000);
        assertThat(c.region()).isEqualTo("청주·충북 근교");
        assertThat(c.amenities()).containsExactly("노래방", "바베큐");
        assertThat(c.category()).isEqualTo(PostCategory.PENSION);
    }

    @Test
    void 식당_예산은_1인_기준이라_인원을_곱하고_나머지는_총액_그대로다() {
        ParsedCriteria restaurant = AiPickCriteria.fromConditions(PostCategory.RESTAURANT,
                Map.of("people", 30, "budget", 3));
        assertThat(restaurant.budgetMax()).isEqualTo(900_000); // 1인 3만원 x 30명

        ParsedCriteria bus = AiPickCriteria.fromConditions(PostCategory.CHARTER_BUS, Map.of("people", 40, "budget", 60));
        assertThat(bus.budgetMax()).isEqualTo(600_000);
    }

    @Test
    void 숙박_횟수를_고르지_않았거나_날짜가_없으면_종료일은_비운다() {
        assertThat(AiPickCriteria.fromConditions(PostCategory.PENSION, Map.of("date", "2026-10-15")).endDate()).isNull();
        assertThat(AiPickCriteria.fromConditions(PostCategory.PENSION, Map.of("nights", "1박")).startDate()).isNull();
        assertThat(AiPickCriteria.fromConditions(PostCategory.PENSION, Map.of("date", "내일")).startDate()).isNull();
    }

    @Test
    void 전국_어디든은_지역_조건이_없고_조건이_비어_있어도_동작한다() {
        assertThat(AiPickCriteria.fromConditions(null, Map.of("region", "전국 어디든")).region()).isNull();

        ParsedCriteria empty = AiPickCriteria.fromConditions(null, null);
        assertThat(empty.hasCategoryFilter()).isFalse();
        assertThat(empty.amenities()).isEmpty();
    }

    @Test
    void GPT_결과가_있으면_비어_있는_항목만_요청서_값으로_채운다() {
        ParsedCriteria parsed = new ParsedCriteria("경기", null, null, 15, null, null,
                PostCategory.RESTAURANT, null, List.of());

        ParsedCriteria merged = AiPickCriteria.merge(parsed, null,
                Map.of("date", "2026-10-15", "people", 99, "budget", 100, "region", "강원"));

        assertThat(merged.region()).isEqualTo("경기");        // GPT 값 우선
        assertThat(merged.headcount()).isEqualTo(15);          // GPT 값 우선
        assertThat(merged.startDate()).isEqualTo(DATE);        // GPT 가 못 뽑아서 요청서 값으로 채움
        assertThat(merged.budgetMax()).isEqualTo(1_000_000);   // GPT 가 못 뽑아서 요청서 값으로 채움
        assertThat(merged.category()).isEqualTo(PostCategory.RESTAURANT);
    }

    @Test
    void 사용자가_고른_카테고리가_GPT의_카테고리와_그룹보다_우선한다() {
        ParsedCriteria parsed = new ParsedCriteria(null, null, null, null, null, null,
                null, CategoryGroup.LODGING, List.of());

        ParsedCriteria merged = AiPickCriteria.merge(parsed, PostCategory.CHARTER_BUS, Map.of());

        assertThat(merged.category()).isEqualTo(PostCategory.CHARTER_BUS);
        assertThat(merged.categoryGroup()).isNull();
        // 고르지 않았다면 GPT 의 그룹을 그대로 쓴다
        assertThat(AiPickCriteria.merge(parsed, null, Map.of()).categoryGroup()).isEqualTo(CategoryGroup.LODGING);
    }

    @Test
    void GPT_결과가_없으면_요청서_값만_쓴다() {
        ParsedCriteria merged = AiPickCriteria.merge(null, PostCategory.WORKSHOP, Map.of("people", 50));

        assertThat(merged.category()).isEqualTo(PostCategory.WORKSHOP);
        assertThat(merged.headcount()).isEqualTo(50);
    }
}
