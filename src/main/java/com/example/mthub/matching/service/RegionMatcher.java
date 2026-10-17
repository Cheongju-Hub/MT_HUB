package com.example.mthub.matching.service;

import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

// ✅ 지역 비교 — "경기도 가평군", "가평", "충청북도 청주시", "충북 청주"처럼 같은 곳을 다르게 쓴 표기를 같게 본다
// 비교 기준은 원하는 지역에서 가장 구체적인 말(마지막 단어)이다: "경기도 가평군" -> "가평", "경기도" -> "경기"
//  - 도 이름은 약칭으로 통일하고(충청북도 -> 충북), 시/군/구/도 같은 접미사는 뗀다 (가평군 -> 가평)
//  - "청주·충북 근교"처럼 후보가 여러 개면 ·|,/ 로 나눠서 하나라도 맞으면 일치
public final class RegionMatcher {

    private static final Map<String, String> PROVINCE_ALIASES = Map.ofEntries(
            Map.entry("충청북도", "충북"), Map.entry("충청남도", "충남"),
            Map.entry("경상북도", "경북"), Map.entry("경상남도", "경남"),
            Map.entry("전라북도", "전북"), Map.entry("전라남도", "전남"),
            Map.entry("전북특별자치도", "전북"), Map.entry("강원특별자치도", "강원"),
            Map.entry("제주특별자치도", "제주"));
    private static final Pattern SUFFIX = Pattern.compile("(특별자치도|특별자치시|특별시|광역시|도|시|군|구)$");
    private static final Pattern ALTERNATIVE_SEPARATOR = Pattern.compile("[·|,/]");
    private static final List<String> SOFT_WORDS = List.of("근교", "근처", "인근", "주변");

    private RegionMatcher() {
    }

    /** "대전 근처", "청주·충북 근교"처럼 정확히 그 지역이 아니어도 된다는 뜻의 표현이 들어 있는지 */
    public static boolean isSoft(String text) {
        return text != null && SOFT_WORDS.stream().anyMatch(text::contains);
    }

    /** wanted(원하는 지역) 가 actual(서비스 지역) 과 같은 곳인지. wanted 에 비교할 말이 없으면 조건 없음으로 보고 true */
    public static boolean matches(String wanted, String actual) {
        List<String> keys = ALTERNATIVE_SEPARATOR.splitAsStream(wanted == null ? "" : wanted)
                .map(RegionMatcher::specificKey)
                .filter(key -> !key.isBlank())
                .toList();
        if (keys.isEmpty()) return true;
        if (actual == null || actual.isBlank()) return false;

        String normalizedActual = normalizeAll(actual);
        return keys.stream().anyMatch(normalizedActual::contains);
    }

    // 후보 하나에서 가장 구체적인 말 (마지막 단어, 근교/근처 같은 표현은 뺀다)
    private static String specificKey(String alternative) {
        String cleaned = alternative;
        for (String soft : SOFT_WORDS) {
            cleaned = cleaned.replace(soft, "");
        }
        String[] words = cleaned.trim().split("\\s+");
        return normalize(words[words.length - 1]);
    }

    private static String normalizeAll(String region) {
        StringBuilder sb = new StringBuilder();
        for (String word : region.trim().split("\\s+")) {
            sb.append(normalize(word)).append(' ');
        }
        return sb.toString();
    }

    static String normalize(String word) {
        String w = word.trim();
        String alias = PROVINCE_ALIASES.get(w);
        if (alias != null) return alias;
        // 두 글자 이하(대구, 광주, 서울 등)는 접미사처럼 보여도 이름의 일부라서 떼지 않는다
        return w.length() > 2 ? SUFFIX.matcher(w).replaceFirst("") : w;
    }
}
