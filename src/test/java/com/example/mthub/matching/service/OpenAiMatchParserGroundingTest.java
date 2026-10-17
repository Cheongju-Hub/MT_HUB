package com.example.mthub.matching.service;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class OpenAiMatchParserGroundingTest {

    private static ParsedCriteria withCategory(PostCategory category) {
        return new ParsedCriteria("대전", null, null, 20, null, null, category, null, List.of("바베큐"));
    }

    @Test
    void 원문에_근거가_없는_숙박_카테고리는_숙박_그룹으로_낮춘다() {
        // "1박", "바베큐장"만 있고 펜션이라는 말은 없는데 모델이 PENSION 으로 추측한 경우
        ParsedCriteria grounded = OpenAiMatchParser.groundCategory(withCategory(PostCategory.PENSION),
                "10월 15일 1박, 대전 근처, 20명, 바베큐장 있었으면");

        assertThat(grounded.category()).isNull();
        assertThat(grounded.categoryGroup()).isEqualTo(CategoryGroup.LODGING);
        assertThat(grounded.amenities()).containsExactly("바베큐"); // 나머지 조건은 그대로
        assertThat(grounded.headcount()).isEqualTo(20);
    }

    @Test
    void 원문에_유형을_가리키는_말이_있으면_그대로_둔다() {
        ParsedCriteria pension = withCategory(PostCategory.PENSION);
        assertThat(OpenAiMatchParser.groundCategory(pension, "가평 풀빌라 30명")).isSameAs(pension);

        ParsedCriteria restaurant = withCategory(PostCategory.RESTAURANT);
        assertThat(OpenAiMatchParser.groundCategory(restaurant, "회식 장소 찾아요")).isSameAs(restaurant);

        ParsedCriteria workshop = withCategory(PostCategory.WORKSHOP);
        assertThat(OpenAiMatchParser.groundCategory(workshop, "워크숍 할 수 있는 공간")).isSameAs(workshop);
    }

    @Test
    void 숙박이_아닌_카테고리가_근거가_없으면_필터_없음으로_낮춘다() {
        ParsedCriteria grounded = OpenAiMatchParser.groundCategory(withCategory(PostCategory.CHARTER_BUS), "20명이 갈 곳 추천");

        assertThat(grounded.category()).isNull();
        assertThat(grounded.categoryGroup()).isNull();
    }

    @Test
    void 카테고리가_없으면_손대지_않는다() {
        ParsedCriteria none = withCategory(null);

        assertThat(OpenAiMatchParser.groundCategory(none, "아무 문장")).isSameAs(none);
    }

    @Test
    void 이미_숙박_그룹이면_그룹을_유지한다() {
        ParsedCriteria grouped = new ParsedCriteria(null, null, null, 10, null, null,
                PostCategory.PENSION, CategoryGroup.LODGING, List.of());

        ParsedCriteria grounded = OpenAiMatchParser.groundCategory(grouped, "잘 곳 찾아요");

        assertThat(grounded.category()).isNull();
        assertThat(grounded.categoryGroup()).isEqualTo(CategoryGroup.LODGING);
    }
}
