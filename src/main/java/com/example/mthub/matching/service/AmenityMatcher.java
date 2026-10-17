package com.example.mthub.matching.service;

import java.util.List;
import java.util.Set;

// ✅ 시설/조건 키워드 비교 — 사용자는 "바비큐"라고 쓰고 호스트는 "바베큐장"이라고 쓰는 식의 표기 차이를 같게 본다
// 서비스 소개글에 그 키워드(또는 같은 뜻의 말)가 들어 있으면 일치로 본다. 새 동의어는 SYNONYMS 에 한 줄 추가
public final class AmenityMatcher {

    private static final List<Set<String>> SYNONYMS = List.of(
            Set.of("바베큐", "바비큐", "bbq", "숯불"),
            Set.of("노래방", "코인노래방", "가라오케"),
            Set.of("수영장", "풀장", "워터파크"),
            Set.of("주차", "주차장"),
            Set.of("취사", "조리", "주방", "부엌"),
            Set.of("반려동물", "반려견", "애견", "펫", "강아지"),
            Set.of("빔프로젝터", "프로젝터", "빔프", "스크린"),
            Set.of("마당", "잔디", "정원"),
            Set.of("와이파이", "wifi", "wi-fi"),
            Set.of("마이크", "음향", "스피커"));

    private AmenityMatcher() {
    }

    /** keyword 또는 그와 같은 뜻의 말이 text 에 들어 있는지 */
    public static boolean matches(String keyword, String text) {
        if (keyword == null || keyword.isBlank() || text == null) return false;
        String key = normalize(keyword);
        String haystack = normalize(text);
        if (haystack.contains(key)) return true;

        for (Set<String> group : SYNONYMS) {
            // "주차 넉넉"처럼 동의어 단어가 포함된 표현도 그 그룹으로 본다
            boolean sameGroup = group.stream().anyMatch(term -> key.contains(term) || term.equals(key));
            if (sameGroup && group.stream().anyMatch(haystack::contains)) {
                return true;
            }
        }
        return false;
    }

    private static String normalize(String text) {
        return text.toLowerCase().replaceAll("\\s+", "");
    }
}
