package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class OpenAiMatchParserDateTest {

    private static final LocalDate TODAY = LocalDate.of(2026, 10, 17);

    private static ParsedCriteria withDates(LocalDate start, LocalDate end) {
        return new ParsedCriteria("대전", start, end, 20, null, null, null, null, List.of());
    }

    @Test
    void 이미_지난_날짜는_다음_해로_옮기고_종료일도_같이_옮긴다() {
        // 오늘이 10/17 일 때 "10월 15일~16일" 은 올해(이미 지남)가 아니라 내년이다
        ParsedCriteria rolled = OpenAiMatchParser.rollPastDatesForward(
                withDates(LocalDate.of(2026, 10, 15), LocalDate.of(2026, 10, 16)), TODAY);

        assertThat(rolled.startDate()).isEqualTo(LocalDate.of(2027, 10, 15));
        assertThat(rolled.endDate()).isEqualTo(LocalDate.of(2027, 10, 16));
        assertThat(rolled.region()).isEqualTo("대전"); // 나머지 값은 그대로
        assertThat(rolled.headcount()).isEqualTo(20);
    }

    @Test
    void 오늘이거나_앞으로의_날짜는_그대로_둔다() {
        ParsedCriteria today = withDates(TODAY, TODAY.plusDays(1));
        ParsedCriteria future = withDates(LocalDate.of(2026, 12, 20), null);

        assertThat(OpenAiMatchParser.rollPastDatesForward(today, TODAY)).isSameAs(today);
        assertThat(OpenAiMatchParser.rollPastDatesForward(future, TODAY)).isSameAs(future);
    }

    @Test
    void 시작일_없이_종료일만_있는_값은_버린다() {
        ParsedCriteria rolled = OpenAiMatchParser.rollPastDatesForward(withDates(null, LocalDate.of(2026, 10, 18)), TODAY);

        assertThat(rolled.startDate()).isNull();
        assertThat(rolled.endDate()).isNull();
        assertThat(rolled.headcount()).isEqualTo(20);
    }

    @Test
    void 날짜가_없으면_그대로_둔다() {
        ParsedCriteria none = withDates(null, null);

        assertThat(OpenAiMatchParser.rollPastDatesForward(none, TODAY)).isSameAs(none);
    }

    @Test
    void 종료일이_없어도_시작일만_옮긴다() {
        ParsedCriteria rolled = OpenAiMatchParser.rollPastDatesForward(withDates(LocalDate.of(2026, 3, 1), null), TODAY);

        assertThat(rolled.startDate()).isEqualTo(LocalDate.of(2027, 3, 1));
        assertThat(rolled.endDate()).isNull();
    }

    @Test
    void 여러_해_전_날짜도_오늘_이후가_될_때까지_옮긴다() {
        ParsedCriteria rolled = OpenAiMatchParser.rollPastDatesForward(withDates(LocalDate.of(2023, 11, 5), null), TODAY);

        assertThat(rolled.startDate()).isEqualTo(LocalDate.of(2026, 11, 5));
    }
}
