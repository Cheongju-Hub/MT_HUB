package com.example.mthub.matching.dto;

import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class ParsedCriteriaTest {

    private final ObjectMapper objectMapper = new ObjectMapper().registerModule(new JavaTimeModule());

    private ParsedCriteria parse(String json) throws Exception {
        return objectMapper.readerFor(ParsedCriteria.class)
                .with(DeserializationFeature.READ_UNKNOWN_ENUM_VALUES_AS_NULL)
                .readValue(json);
    }

    @Test
    void 정의된_카테고리는_enum으로_변환된다() throws Exception {
        ParsedCriteria criteria = parse("{\"category\":\"CHARTER_BUS\",\"amenities\":[]}");

        assertThat(criteria.category()).isEqualTo(PostCategory.CHARTER_BUS);
    }

    @Test
    void 포괄_표현은_카테고리_그룹으로_변환된다() throws Exception {
        ParsedCriteria criteria = parse("{\"category\":null,\"categoryGroup\":\"LODGING\",\"amenities\":[]}");

        assertThat(criteria.category()).isNull();
        assertThat(criteria.categoryGroup()).isEqualTo(CategoryGroup.LODGING);
    }

    @Test
    void 정의되지_않은_카테고리는_null로_처리된다() throws Exception {
        ParsedCriteria criteria = parse("{\"category\":\"NO_SUCH_CATEGORY\",\"amenities\":[]}");

        assertThat(criteria.category()).isNull();
    }
}
