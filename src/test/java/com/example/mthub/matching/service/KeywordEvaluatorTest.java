package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.user.entity.User;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class KeywordEvaluatorTest {

    private static final LocalDate DEC20 = LocalDate.of(2026, 12, 20);

    private static HostService service(PostCategory category, String description, String optionDescription, int price, int capacity) {
        User host = User.builder().userId(10L).name("호스트").email("h@test.com").password("x").build();
        HostService hs = HostService.builder().serviceId(1L).host(host).title("가평 숲속 펜션")
                .description(description).region("경기 가평군").category(category).build();
        hs.getOptions().add(ServiceOption.builder().optionId(100L).hostService(hs).name("독채 A동")
                .description(optionDescription).price(price).capacity(capacity).build());
        return hs;
    }

    private static ParsedCriteria criteria(String region, LocalDate start, LocalDate end, Integer headcount,
                                           Integer budgetMax, PostCategory category, CategoryGroup group, String... amenities) {
        return new ParsedCriteria(region, start, end, headcount, null, budgetMax, category, group, List.of(amenities));
    }

    @Test
    void 말한_조건을_모두_만족하면_100퍼센트다() {
        HostService hs = service(PostCategory.PENSION, "바베큐 가능, 노래방 있음", "최대 20명", 300_000, 20);
        ParsedCriteria c = criteria("가평", DEC20, DEC20.plusDays(1), 20, 1_000_000, PostCategory.PENSION, null, "바비큐", "노래방");

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0), c, 300_000, true);

        assertThat(r.matched()).containsExactly("펜션", "가평", "12/20~12/21 이용 가능", "20명 수용", "예산 이내", "바비큐", "노래방");
        assertThat(r.missed()).isEmpty();
        assertThat(r.percent()).isEqualTo(100);
    }

    @Test
    void 만족하지_못하는_조건은_빠진_키워드로_나오고_일치율에_반영된다() {
        // 노래방 없음, 예산 초과: 6개 조건 중 4개 일치 -> 67%
        HostService hs = service(PostCategory.PENSION, "바베큐 가능", "최대 20명", 900_000, 20);
        ParsedCriteria c = criteria("가평", null, null, 20, 500_000, PostCategory.PENSION, null, "바비큐", "노래방");

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0), c, 900_000, true);

        assertThat(r.matched()).containsExactly("펜션", "가평", "20명 수용", "바비큐");
        assertThat(r.missed()).containsExactly("예산 초과", "노래방");
        assertThat(r.percent()).isEqualTo(67);
    }

    @Test
    void 시설_키워드는_옵션_설명에_적혀_있어도_일치한다() {
        HostService hs = service(PostCategory.PENSION, "조용한 펜션", "수영장 포함, 바베큐 세트 제공", 300_000, 20);
        ParsedCriteria c = criteria(null, null, null, null, null, PostCategory.PENSION, null, "수영장", "바비큐");

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0), c, 300_000, false);

        assertThat(r.matched()).contains("수영장", "바비큐");
    }

    @Test
    void 펜션과_전세버스는_수용_인원이_모자라면_객실이나_차량을_여러_개_잡는_것으로_일치로_본다() {
        HostService pension = service(PostCategory.PENSION, "", "", 200_000, 10);
        KeywordEvaluator.Result p = KeywordEvaluator.evaluate(pension, pension.getOptions().get(0),
                criteria(null, null, null, 25, null, PostCategory.PENSION, null), 600_000, false);
        assertThat(p.matched()).contains("25명 수용 (객실 3개)");

        HostService bus = service(PostCategory.CHARTER_BUS, "", "", 500_000, 45);
        KeywordEvaluator.Result b = KeywordEvaluator.evaluate(bus, bus.getOptions().get(0),
                criteria(null, null, null, 100, null, PostCategory.CHARTER_BUS, null), 1_500_000, false);
        assertThat(b.matched()).contains("100명 수용 (차량 3개)");
    }

    @Test
    void 장소나_식당은_수용_인원이_모자라면_빠진_키워드다() {
        HostService workshop = service(PostCategory.WORKSHOP, "", "", 300_000, 10);

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(workshop, workshop.getOptions().get(0),
                criteria(null, null, null, 30, null, PostCategory.WORKSHOP, null), 300_000, false);

        assertThat(r.matched()).containsExactly("워크숍");
        assertThat(r.missed()).containsExactly("30명 수용");
        assertThat(r.percent()).isEqualTo(50);
    }

    @Test
    void 지역이_다르면_빠진_키워드로_나온다() {
        HostService hs = service(PostCategory.PENSION, "", "", 300_000, 20);

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0),
                criteria("충북 청주", null, null, null, null, PostCategory.PENSION, null), 300_000, false);

        assertThat(r.matched()).containsExactly("펜션");
        assertThat(r.missed()).containsExactly("충북 청주");
    }

    @Test
    void 포괄_표현으로_찾으면_숙박_그룹이_일치_키워드로_나온다() {
        HostService hs = service(PostCategory.PENSION, "", "", 300_000, 20);

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0),
                criteria(null, null, null, null, null, null, CategoryGroup.LODGING), 300_000, false);

        assertThat(r.matched()).containsExactly("숙박");
    }

    @Test
    void 말한_조건이_하나도_없으면_일치율은_없다() {
        HostService hs = service(PostCategory.PENSION, "", "", 300_000, 20);

        KeywordEvaluator.Result r = KeywordEvaluator.evaluate(hs, hs.getOptions().get(0),
                criteria(null, null, null, null, null, null, null), 300_000, false);

        assertThat(r.matched()).isEmpty();
        assertThat(r.missed()).isEmpty();
        assertThat(r.percent()).isNull();
    }
}
