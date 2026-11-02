package com.example.mthub.matching.service;

import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class KeywordEvaluatorAmenityTextTest {

    @Test
    void 옵션에_입력한_편의시설도_키워드_찾기_대상_글에_들어간다() {
        HostService service = HostService.builder().serviceId(1L).title("가평 펜션").description("조용한 곳").build();
        ServiceOption option = ServiceOption.builder().optionId(10L).hostService(service).name("큰방")
                .price(100_000).capacity(10).amenities(new ArrayList<>(List.of("바비큐", "와이파이"))).build();
        service.getOptions().add(option);

        String text = KeywordEvaluator.searchableText(service);

        assertThat(text).contains("바비큐", "와이파이");
        assertThat(AmenityMatcher.matches("바베큐", text)).isTrue(); // 같은 뜻의 표기도 일치
    }
}
