package com.example.mthub.matching.service;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class AmenityMatcherTest {

    @Test
    void 같은_말이_들어_있으면_일치한다() {
        assertThat(AmenityMatcher.matches("노래방", "넓은 마당과 노래방이 있는 펜션")).isTrue();
        assertThat(AmenityMatcher.matches("수영장", "야외 수영장 완비")).isTrue();
        assertThat(AmenityMatcher.matches("수영장", "조용한 독채 펜션")).isFalse();
    }

    @Test
    void 표기가_달라도_같은_뜻이면_일치한다() {
        // 사용자는 "바비큐", 호스트는 "바베큐장"이라고 쓴 경우
        assertThat(AmenityMatcher.matches("바비큐", "바베큐장 가능")).isTrue();
        assertThat(AmenityMatcher.matches("바베큐", "BBQ 그릴 제공")).isTrue();
        assertThat(AmenityMatcher.matches("반려동물", "애견 동반 가능")).isTrue();
        assertThat(AmenityMatcher.matches("빔프로젝터", "회의용 프로젝터 구비")).isTrue();
    }

    @Test
    void 프론트_선택지_표현도_같은_그룹으로_본다() {
        // 요청서 선택지: "주차 넉넉", "마당·잔디", "취사 가능"
        assertThat(AmenityMatcher.matches("주차 넉넉", "대형 주차장 보유")).isTrue();
        assertThat(AmenityMatcher.matches("마당·잔디", "넓은 잔디 마당")).isTrue();
        assertThat(AmenityMatcher.matches("취사 가능", "주방 완비, 조리 가능")).isTrue();
        assertThat(AmenityMatcher.matches("주차 넉넉", "역에서 도보 5분")).isFalse();
    }

    @Test
    void 대소문자와_띄어쓰기는_무시한다() {
        assertThat(AmenityMatcher.matches("wifi", "무료 WiFi 제공")).isTrue();
        assertThat(AmenityMatcher.matches("노 래 방", "코인노래방 있음")).isTrue();
    }

    @Test
    void 키워드나_글이_없으면_일치하지_않는다() {
        assertThat(AmenityMatcher.matches(null, "바베큐")).isFalse();
        assertThat(AmenityMatcher.matches("  ", "바베큐")).isFalse();
        assertThat(AmenityMatcher.matches("바베큐", null)).isFalse();
    }

    @Test
    void 사전에_없는_키워드는_글자_그대로_비교한다() {
        assertThat(AmenityMatcher.matches("카약", "카약 체험 가능")).isTrue();
        assertThat(AmenityMatcher.matches("카약", "수영장 있음")).isFalse();
    }
}
