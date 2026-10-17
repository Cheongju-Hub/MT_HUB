package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

// ✅ 실제 OpenAI 를 호출해서 문장 분석 품질을 확인하는 테스트 — 키가 없으면 건너뛴다 (호출마다 소액의 토큰이 든다)
// 키 설정: backend/config/application.yaml 에 openai.api-key 를 넣거나 환경변수 OPENAI_API_KEY 를 설정
//   ./gradlew test --tests "*OpenAiMatchParserLiveTest" --console=plain
@SpringBootTest
class OpenAiMatchParserLiveTest {

    @Autowired private OpenAiMatchParser parser;

    @BeforeEach
    void requireKey() {
        assumeTrue(parser.isAvailable(), "OPENAI_API_KEY 가 설정되지 않아 건너뜁니다");
    }

    @Test
    void 프론트_예시_문장에서_날짜_인원_예산_지역_시설을_뽑는다() {
        ParsedCriteria c = parser.parse("10월 15일~16일 1박, 대전 근처, 20명, 1인당 3~5만원, 바베큐장 있었으면");

        System.out.println("[live] " + c);
        assertThat(c.headcount()).isEqualTo(20);
        assertThat(c.region()).contains("대전");
        // 1인당 3~5만원 x 20명 = 총액 60만~100만원
        assertThat(c.budgetMin()).isBetween(550_000, 650_000);
        assertThat(c.budgetMax()).isBetween(950_000, 1_050_000);
        assertThat(c.startDate()).isNotNull();
        assertThat(c.startDate().getMonthValue()).isEqualTo(10);
        assertThat(c.startDate().getDayOfMonth()).isEqualTo(15);
        assertThat(c.startDate()).isAfterOrEqualTo(LocalDate.now()); // 연도가 없으면 오늘 이후로 해석
        assertThat(c.endDate()).isEqualTo(c.startDate().plusDays(1));
        assertThat(String.join(",", c.amenities())).contains("바베큐");
        // 유형을 가리키는 말이 없고(1박, 바베큐장뿐) 숙박 문맥이므로 펜션으로 단정하지 않고 숙박 그룹으로 본다
        assertThat(c.category()).isNull();
        assertThat(c.categoryGroup()).isEqualTo(CategoryGroup.LODGING);
    }

    @Test
    void 지역은_도_단위로_뭉뚱그리지_않고_원문의_시군까지_뽑는다() {
        ParsedCriteria gapyeong = parser.parse("가평 펜션");
        ParsedCriteria cheongju = parser.parse("충북 청주에서 20명이 묵을 곳");

        System.out.println("[live] " + gapyeong + " / " + cheongju);
        assertThat(gapyeong.region()).contains("가평");
        assertThat(cheongju.region()).contains("청주");
        // 뽑은 지역이 서비스 지역 표기와 실제로 이어지는지 (가평은 가평만, 청주는 청주만)
        assertThat(RegionMatcher.matches(gapyeong.region(), "경기 가평군")).isTrue();
        assertThat(RegionMatcher.matches(gapyeong.region(), "충북 청주")).isFalse();
        assertThat(RegionMatcher.matches(cheongju.region(), "충북 청주")).isTrue();
        assertThat(RegionMatcher.matches(cheongju.region(), "경기 가평군")).isFalse();
    }

    @Test
    void 구체적인_카테고리는_그_카테고리로_분류한다() {
        String[][] cases = {
                {"가평 풀빌라 펜션 30명", "PENSION"},
                {"대전에서 출발하는 전세버스 45인승 왕복", "CHARTER_BUS"},
                {"단체 식사할 식당 50명", "RESTAURANT"},
                {"워크숍 할 수 있는 공간 20명", "WORKSHOP"},
                {"생일 파티룸 8명 대관", "PARTY_ROOM"},
        };
        org.assertj.core.api.SoftAssertions soft = new org.assertj.core.api.SoftAssertions();
        for (String[] c : cases) {
            ParsedCriteria parsed = parser.parse(c[0]);
            System.out.println("[live] " + c[0] + " -> category=" + parsed.category() + " group=" + parsed.categoryGroup());
            soft.assertThat(parsed.category()).as(c[0]).isEqualTo(PostCategory.valueOf(c[1]));
        }
        soft.assertAll();
    }

    @Test
    void 숙소처럼_포괄적인_말은_카테고리_대신_숙박_그룹으로_분류한다() {
        ParsedCriteria c = parser.parse("숙소 추천해줘 40명이에요");

        System.out.println("[live] " + c);
        assertThat(c.category()).isNull();
        assertThat(c.categoryGroup()).isEqualTo(CategoryGroup.LODGING);
        assertThat(c.headcount()).isEqualTo(40);
    }

    @Test
    void 총액_예산과_인당_예산을_총액으로_환산한다() {
        ParsedCriteria perPerson = parser.parse("식당 50명 1인당 2만원");
        ParsedCriteria total = parser.parse("펜션 20명 총 150만원 이하");

        System.out.println("[live] " + perPerson + " / " + total);
        assertThat(perPerson.budgetMax()).isBetween(950_000, 1_050_000);
        assertThat(total.budgetMax()).isBetween(1_450_000, 1_550_000);
    }

    @Test
    void 조건이_없는_문장은_빈_값으로_돌아오고_오류가_나지_않는다() {
        ParsedCriteria c = parser.parse("안녕하세요 오늘 날씨 어때요");

        System.out.println("[live] " + c);
        assertThat(c.category()).isNull();
        assertThat(c.categoryGroup()).isNull();
        assertThat(c.headcount()).isNull();
    }
}
