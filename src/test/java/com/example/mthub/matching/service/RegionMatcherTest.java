package com.example.mthub.matching.service;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class RegionMatcherTest {

    @Test
    void 시군_단위로_말하면_그_시군만_일치한다() {
        assertThat(RegionMatcher.matches("가평", "경기 가평군")).isTrue();
        assertThat(RegionMatcher.matches("경기도 가평군", "경기 가평군")).isTrue();
        assertThat(RegionMatcher.matches("경기도 가평", "가평")).isTrue();     // 서비스가 도 이름 없이 써도 일치
        assertThat(RegionMatcher.matches("가평", "충북 청주")).isFalse();       // 보고된 문제: 가평으로 찾는데 청주가 나옴
        assertThat(RegionMatcher.matches("경기도 가평군", "경기 수원시")).isFalse(); // 같은 도라도 시군이 다르면 제외
    }

    @Test
    void 도_단위로_말하면_그_도의_모든_시군이_일치한다() {
        assertThat(RegionMatcher.matches("경기도", "경기 가평군")).isTrue();
        assertThat(RegionMatcher.matches("경기도", "경기 수원시")).isTrue();
        assertThat(RegionMatcher.matches("경기도", "충북 청주")).isFalse();
        assertThat(RegionMatcher.matches("강원도", "강원 속초시")).isTrue();
        assertThat(RegionMatcher.matches("강원특별자치도", "강원 속초")).isTrue();
    }

    @Test
    void 도_이름의_긴_표기와_약칭을_같게_본다() {
        assertThat(RegionMatcher.matches("충청북도", "충북 청주")).isTrue();
        assertThat(RegionMatcher.matches("충청북도 청주시", "충북 청주")).isTrue();
        assertThat(RegionMatcher.matches("충북", "충청북도 청주시")).isTrue();
        assertThat(RegionMatcher.matches("경상남도", "경남 통영")).isTrue();
        assertThat(RegionMatcher.matches("전라남도", "전남 여수")).isTrue();
        assertThat(RegionMatcher.matches("제주특별자치도", "제주 서귀포")).isTrue();
        assertThat(RegionMatcher.matches("충청북도", "충남 천안")).isFalse();
    }

    @Test
    void 광역시와_특별시도_접미사를_떼고_비교한다() {
        assertThat(RegionMatcher.matches("대전광역시", "대전 유성구")).isTrue();
        assertThat(RegionMatcher.matches("서울특별시", "서울 강남구")).isTrue();
        assertThat(RegionMatcher.matches("세종특별자치시", "세종")).isTrue();
        assertThat(RegionMatcher.matches("대구", "대구광역시 중구")).isTrue();
        assertThat(RegionMatcher.matches("대전", "서울 강남구")).isFalse();
    }

    @Test
    void 두_글자_이름은_접미사처럼_보여도_떼지_않는다() {
        // "광주"(광주광역시)를 "광"으로 줄이거나, "구미"에서 "미"만 남기지 않는다
        assertThat(RegionMatcher.normalize("광주")).isEqualTo("광주");
        assertThat(RegionMatcher.normalize("구미")).isEqualTo("구미");
        assertThat(RegionMatcher.normalize("구미시")).isEqualTo("구미");
        assertThat(RegionMatcher.matches("광주", "광주광역시")).isTrue();
    }

    @Test
    void 후보가_여러_개면_하나라도_맞으면_일치한다() {
        assertThat(RegionMatcher.matches("청주·충북 근교", "충북 제천")).isTrue();  // 충북
        assertThat(RegionMatcher.matches("충남·대전", "대전 서구")).isTrue();
        assertThat(RegionMatcher.matches("충남·대전", "경기 가평군")).isFalse();
        assertThat(RegionMatcher.matches("가평,양평", "경기 양평군")).isTrue();
    }

    @Test
    void 서비스_지역이_없으면_일치하지_않고_비교할_말이_없으면_조건_없음이다() {
        assertThat(RegionMatcher.matches("가평", null)).isFalse();
        assertThat(RegionMatcher.matches("가평", "  ")).isFalse();
        assertThat(RegionMatcher.matches(null, "충북 청주")).isTrue();
        assertThat(RegionMatcher.matches("  ", "충북 청주")).isTrue();
        assertThat(RegionMatcher.matches("근처", "충북 청주")).isTrue();
    }

    @Test
    void 근처_근교_같은_표현을_붙여도_그_지역_이름으로만_정확히_비교한다() {
        // "대전 근처"라고 해도 다른 지역까지 넓혀 주지 않는다 (지역을 만족하지 못하면 제외)
        assertThat(RegionMatcher.matches("대전 근처", "대전 유성구")).isTrue();
        assertThat(RegionMatcher.matches("대전 근처", "충북 청주")).isFalse();
        assertThat(RegionMatcher.matches("서울 인근", "서울 강남구")).isTrue();
        assertThat(RegionMatcher.matches("서울 인근", "경기 가평군")).isFalse();
        assertThat(RegionMatcher.matches("청주·충북 근교", "충북 제천")).isTrue();
        assertThat(RegionMatcher.matches("청주·충북 근교", "경기 가평군")).isFalse();
    }
}
