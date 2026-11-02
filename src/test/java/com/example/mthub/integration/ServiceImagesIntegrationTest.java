package com.example.mthub.integration;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// 서비스/옵션 사진 여러 장 등록, 삭제, 순서 변경과 옵션 상세 — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
// (롤백되면 저장된 파일도 함께 지워진다)
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ServiceImagesIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private jakarta.persistence.EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private String otherHostToken;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("img-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("img-guest-" + suffix + "@test.com");
        otherHostToken = signupAndLogin("img-other-" + suffix + "@test.com");
    }

    // ---------- 서비스 사진 ----------

    @Test
    void 서비스를_등록하면서_사진을_여러_장_올릴_수_있다() throws Exception {
        String body = createServiceWithImages(hostToken, "사진 펜션", 3).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<Integer>>read(body, "$.data.images[*].sortOrder")).containsExactly(0, 1, 2);
        assertThat(JsonPath.<List<String>>read(body, "$.data.images[*].url")).hasSize(3).doesNotHaveDuplicates();
        // 대표 사진(imageUrl)은 첫 번째 사진
        assertThat(JsonPath.<String>read(body, "$.data.imageUrl")).isEqualTo(JsonPath.read(body, "$.data.images[0].url"));
    }

    @Test
    void 사진_없이도_서비스를_등록할_수_있고_JSON_등록도_그대로_된다() throws Exception {
        String multipartNoImages = createServiceWithImages(hostToken, "사진 없는 펜션", 0).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(multipartNoImages, "$.data.images")).isEmpty();
        assertThat(JsonPath.<Object>read(multipartNoImages, "$.data.imageUrl")).isNull();

        String json = mockMvc.perform(auth(post("/api/services"), hostToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(serviceBody("JSON 펜션"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(json, "$.data.images")).isEmpty();
    }

    @Test
    void 사진을_여러_장_추가하고_순서를_바꾸면_맨_앞_사진이_대표가_된다() throws Exception {
        long serviceId = createService(hostToken, "순서 펜션");

        String added = addServiceImages(hostToken, serviceId, 3).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        List<Integer> ids = JsonPath.read(added, "$.data.images[*].imageId");
        List<String> urls = JsonPath.read(added, "$.data.images[*].url");
        assertThat(ids).hasSize(3);

        // 뒤집으면 마지막 사진이 대표가 된다
        String reordered = mockMvc.perform(auth(put("/api/services/" + serviceId + "/images/order"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("imageIds", List.of(ids.get(2), ids.get(1), ids.get(0))))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(reordered, "$.data.images[*].url"))
                .containsExactly(urls.get(2), urls.get(1), urls.get(0));
        assertThat(JsonPath.<String>read(reordered, "$.data.imageUrl")).isEqualTo(urls.get(2));

        // 사진을 더 추가하면 뒤에 붙는다
        String more = addServiceImages(hostToken, serviceId, 1).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Integer>>read(more, "$.data.images[*].sortOrder")).containsExactly(0, 1, 2, 3);
        assertThat(JsonPath.<String>read(more, "$.data.images[0].url")).isEqualTo(urls.get(2));
    }

    @Test
    void 사진을_지우면_나머지_순서가_이어지고_대표가_바뀐다() throws Exception {
        long serviceId = createService(hostToken, "삭제 펜션");
        String added = addServiceImages(hostToken, serviceId, 3).andReturn().getResponse().getContentAsString();
        List<Integer> ids = JsonPath.read(added, "$.data.images[*].imageId");
        List<String> urls = JsonPath.read(added, "$.data.images[*].url");

        String afterDelete = mockMvc.perform(auth(delete("/api/services/" + serviceId + "/images/" + ids.get(0)), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<Integer>>read(afterDelete, "$.data.images[*].sortOrder")).containsExactly(0, 1);
        assertThat(JsonPath.<String>read(afterDelete, "$.data.imageUrl")).isEqualTo(urls.get(1));
        mockMvc.perform(auth(delete("/api/services/" + serviceId + "/images/" + ids.get(0)), hostToken))
                .andExpect(status().isNotFound());
    }

    @Test
    void 사진은_최대_10장이고_허용하지_않는_형식은_하나도_저장되지_않는다() throws Exception {
        long serviceId = createService(hostToken, "한도 펜션");
        addServiceImages(hostToken, serviceId, 8).andExpect(status().isCreated());

        addServiceImages(hostToken, serviceId, 3).andExpect(status().isBadRequest()); // 8 + 3 > 10
        addServiceImages(hostToken, serviceId, 2).andExpect(status().isCreated());     // 8 + 2 = 10

        // 형식이 잘못된 파일이 섞이면 전체를 거절한다 — 앞의 정상 파일도 저장하지 않는다
        long other = createService(hostToken, "형식 펜션");
        MockMultipartHttpServletRequestBuilder request = multipart("/api/services/" + other + "/images")
                .file(image("files", "ok.png")).file(new MockMultipartFile("files", "bad.txt", "text/plain", "x".getBytes()));
        mockMvc.perform(auth(request, hostToken)).andExpect(status().isBadRequest());
        String service = mockMvc.perform(auth(get("/api/services/" + other), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(service, "$.data.images")).isEmpty();
    }

    @Test
    void 사진을_하나도_보내지_않으면_400이다() throws Exception {
        long serviceId = createService(hostToken, "빈 펜션");

        mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/images"), hostToken))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 순서_목록이_현재_사진과_다르면_400이다() throws Exception {
        long serviceId = createService(hostToken, "순서 오류 펜션");
        String added = addServiceImages(hostToken, serviceId, 2).andReturn().getResponse().getContentAsString();
        List<Integer> ids = JsonPath.read(added, "$.data.images[*].imageId");

        for (List<Integer> invalid : List.of(List.of(ids.get(0)), List.of(ids.get(0), ids.get(0)), List.of(ids.get(0), 999999))) {
            mockMvc.perform(auth(put("/api/services/" + serviceId + "/images/order"), hostToken)
                            .contentType(MediaType.APPLICATION_JSON).content(json(Map.of("imageIds", invalid))))
                    .andExpect(status().isBadRequest());
        }
    }

    @Test
    void 내_서비스가_아니면_사진을_바꿀_수_없다() throws Exception {
        long serviceId = createService(hostToken, "남의 펜션");
        String added = addServiceImages(hostToken, serviceId, 1).andReturn().getResponse().getContentAsString();
        int imageId = JsonPath.read(added, "$.data.images[0].imageId");

        addServiceImages(otherHostToken, serviceId, 1).andExpect(status().isForbidden());
        mockMvc.perform(auth(delete("/api/services/" + serviceId + "/images/" + imageId), otherHostToken))
                .andExpect(status().isForbidden());
        mockMvc.perform(auth(put("/api/services/" + serviceId + "/images/order"), otherHostToken)
                        .contentType(MediaType.APPLICATION_JSON).content(json(Map.of("imageIds", List.of(imageId)))))
                .andExpect(status().isForbidden());
    }

    @Test
    void 기존_사진_한_장_API는_대표_사진만_교체하고_나머지는_그대로_둔다() throws Exception {
        long serviceId = createService(hostToken, "교체 펜션");

        // 사진이 없으면 대표 사진으로 추가
        String first = mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/image").file(image("file", "a.png")), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(first, "$.data.images")).hasSize(1);

        addServiceImages(hostToken, serviceId, 2).andExpect(status().isCreated());
        String before = mockMvc.perform(auth(get("/api/services/" + serviceId), hostToken))
                .andReturn().getResponse().getContentAsString();
        List<String> beforeUrls = JsonPath.read(before, "$.data.images[*].url");

        String replaced = mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/image").file(image("file", "b.png")), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        List<String> afterUrls = JsonPath.read(replaced, "$.data.images[*].url");

        assertThat(afterUrls).hasSize(3);
        assertThat(afterUrls.get(0)).isNotEqualTo(beforeUrls.get(0));      // 대표만 바뀜
        assertThat(afterUrls.subList(1, 3)).isEqualTo(beforeUrls.subList(1, 3));
        assertThat(JsonPath.<String>read(replaced, "$.data.imageUrl")).isEqualTo(afterUrls.get(0));
    }

    @Test
    void 서비스_목록과_상세_응답에도_사진이_들어있다() throws Exception {
        long serviceId = createServiceWithImagesAndGetId(hostToken, "목록 펜션", 2);

        String list = mockMvc.perform(auth(get("/api/services"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<Object>>read(list, "$.data[?(@.serviceId==" + serviceId + ")].images[*]")).hasSize(2);
        assertThat(JsonPath.<List<String>>read(list, "$.data[?(@.serviceId==" + serviceId + ")].imageUrl")).singleElement().isNotNull();
    }

    @Test
    void 사진_추가는_파트_이름을_images_로_보내도_된다() throws Exception {
        long serviceId = createService(hostToken, "파트 이름 펜션");
        long optionId = addOption(hostToken, serviceId, "객실A", 100_000, 4);

        String service = mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/images")
                        .file(image("images", "a.png")).file(image("images", "b.png")), hostToken))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(service, "$.data.images")).hasSize(2);

        String option = mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/options/" + optionId + "/images")
                        .file(image("images", "c.png")).file(image("files", "d.png")), hostToken))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(option, "$.data.images")).hasSize(2); // images 와 files 를 섞어도 합쳐서 받는다
    }

    // ---------- 옵션 사진 ----------

    @Test
    void 옵션을_등록하면서_사진을_여러_장_올리고_추가_삭제_순서변경을_할_수_있다() throws Exception {
        long serviceId = createService(hostToken, "옵션 사진 펜션");

        String created = addOptionWithImages(hostToken, serviceId, "객실A", 2).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        long optionId = ((Number) JsonPath.read(created, "$.data.optionId")).longValue();
        assertThat(JsonPath.<List<Integer>>read(created, "$.data.images[*].sortOrder")).containsExactly(0, 1);
        assertThat(JsonPath.<String>read(created, "$.data.imageUrl")).isEqualTo(JsonPath.read(created, "$.data.images[0].url"));

        String added = mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/options/" + optionId + "/images")
                        .file(image("files", "c.png")), hostToken))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        List<Integer> ids = JsonPath.read(added, "$.data.images[*].imageId");
        assertThat(ids).hasSize(3);

        String reordered = mockMvc.perform(auth(put("/api/services/" + serviceId + "/options/" + optionId + "/images/order"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("imageIds", List.of(ids.get(2), ids.get(0), ids.get(1))))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Integer>>read(reordered, "$.data.images[*].imageId")).containsExactly(ids.get(2), ids.get(0), ids.get(1));

        String afterDelete = mockMvc.perform(auth(delete("/api/services/" + serviceId + "/options/" + optionId + "/images/" + ids.get(2)), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Integer>>read(afterDelete, "$.data.images[*].imageId")).containsExactly(ids.get(0), ids.get(1));
        assertThat(JsonPath.<List<Integer>>read(afterDelete, "$.data.images[*].sortOrder")).containsExactly(0, 1);
    }

    @Test
    void 남의_옵션이거나_다른_서비스의_옵션이면_사진을_바꿀_수_없다() throws Exception {
        long serviceId = createService(hostToken, "내 펜션");
        long optionId = addOption(hostToken, serviceId, "객실A", 100_000, 4);
        long otherService = createService(hostToken, "다른 펜션");

        mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/options/" + optionId + "/images")
                        .file(image("files", "a.png")), otherHostToken)).andExpect(status().isForbidden());
        // 서비스 번호와 옵션이 맞지 않음
        mockMvc.perform(auth(multipart("/api/services/" + otherService + "/options/" + optionId + "/images")
                        .file(image("files", "a.png")), hostToken)).andExpect(status().isNotFound());
    }

    @Test
    void 옵션을_지우면_사진도_함께_사라진다() throws Exception {
        long serviceId = createService(hostToken, "삭제 옵션 펜션");
        String created = addOptionWithImages(hostToken, serviceId, "객실A", 2).andReturn().getResponse().getContentAsString();
        long optionId = ((Number) JsonPath.read(created, "$.data.optionId")).longValue();

        mockMvc.perform(auth(delete("/api/services/" + serviceId + "/options/" + optionId), hostToken)).andExpect(status().isOk());

        mockMvc.perform(auth(get("/api/services/" + serviceId + "/options/" + optionId), guestToken)).andExpect(status().isNotFound());
    }

    // ---------- 옵션 상세 ----------

    @Test
    void 옵션_상세는_옵션_서비스_요약_다른_옵션을_한_번에_준다() throws Exception {
        long serviceId = createServiceWithImagesAndGetId(hostToken, "상세 펜션", 2);
        String created = addOptionWithImages(hostToken, serviceId, "객실A", 2).andReturn().getResponse().getContentAsString();
        long optionId = ((Number) JsonPath.read(created, "$.data.optionId")).longValue();
        long otherOptionId = addOption(hostToken, serviceId, "객실B", 300_000, 6);
        entityManager.flush();
        entityManager.clear();

        String body = mockMvc.perform(auth(get("/api/services/" + serviceId + "/options/" + optionId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.name")).isEqualTo("객실A");
        assertThat(JsonPath.<Integer>read(body, "$.data.price")).isEqualTo(200_000);
        assertThat(JsonPath.<Integer>read(body, "$.data.capacity")).isEqualTo(10);
        assertThat(JsonPath.<String>read(body, "$.data.priceUnit")).isEqualTo("1박"); // 펜션은 객실 1박 기준
        assertThat(JsonPath.<List<Object>>read(body, "$.data.images")).hasSize(2);
        assertThat(JsonPath.<String>read(body, "$.data.imageUrl")).isNotBlank();

        assertThat(JsonPath.<String>read(body, "$.data.service.title")).isEqualTo("상세 펜션");
        assertThat(JsonPath.<String>read(body, "$.data.service.categoryLabel")).isEqualTo("펜션");
        assertThat(JsonPath.<String>read(body, "$.data.service.region")).isEqualTo("충북 청주");
        assertThat(JsonPath.<String>read(body, "$.data.service.hostName")).isEqualTo("통합테스트");
        assertThat(JsonPath.<List<Object>>read(body, "$.data.service.images")).hasSize(2);
        assertThat(JsonPath.<Integer>read(body, "$.data.service.reviewCount")).isZero();

        assertThat(JsonPath.<List<Integer>>read(body, "$.data.otherOptions[*].optionId")).containsExactly((int) otherOptionId);
        assertThat(JsonPath.<List<Object>>read(body, "$.data.bookedPeriods")).isEmpty();
    }

    @Test
    void 옵션_상세는_이미_예약된_기간을_숙박은_퇴실일_전날까지로_알려준다() throws Exception {
        long serviceId = createService(hostToken, "예약 펜션");
        long optionId = addOption(hostToken, serviceId, "객실A", 200_000, 10);
        LocalDate start = LocalDate.now().plusDays(30);
        long active = reserve(optionId, start, start.plusDays(2));              // 2박: start, start+1 을 점유
        long cancelled = reserve(optionId, start.plusDays(10), start.plusDays(11));
        mockMvc.perform(auth(patch("/api/reservations/" + cancelled + "/cancel"), guestToken)).andExpect(status().isOk());

        String body = mockMvc.perform(auth(get("/api/services/" + serviceId + "/options/" + optionId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(active).isPositive();
        assertThat(JsonPath.<List<String>>read(body, "$.data.bookedPeriods[*].startDate")).containsExactly(start.toString());
        assertThat(JsonPath.<List<String>>read(body, "$.data.bookedPeriods[*].endDate")).containsExactly(start.plusDays(1).toString());
    }

    @Test
    void 옵션_상세는_없는_옵션이거나_다른_서비스_옵션이면_404이다() throws Exception {
        long serviceId = createService(hostToken, "상세 오류 펜션");
        long optionId = addOption(hostToken, serviceId, "객실A", 100_000, 4);
        long otherService = createService(hostToken, "다른 상세 펜션");

        mockMvc.perform(auth(get("/api/services/" + serviceId + "/options/999999"), guestToken)).andExpect(status().isNotFound());
        mockMvc.perform(auth(get("/api/services/" + otherService + "/options/" + optionId), guestToken)).andExpect(status().isNotFound());
        mockMvc.perform(auth(get("/api/services/999999/options/" + optionId), guestToken)).andExpect(status().isNotFound());
    }

    // ---------- helpers ----------

    private long reserve(long optionId, LocalDate start, LocalDate end) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", end.toString(), "headcount", 2))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private ResultActions createServiceWithImages(String token, String title, int imageCount) throws Exception {
        MockMultipartHttpServletRequestBuilder request = multipart("/api/services")
                .file(new MockMultipartFile("request", "", "application/json", json(serviceBody(title)).getBytes(java.nio.charset.StandardCharsets.UTF_8)));
        for (int i = 0; i < imageCount; i++) {
            request.file(image("images", "photo" + i + ".png"));
        }
        return mockMvc.perform(auth(request, token));
    }

    private long createServiceWithImagesAndGetId(String token, String title, int imageCount) throws Exception {
        String body = createServiceWithImages(token, title, imageCount).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.serviceId")).longValue();
    }

    private ResultActions addServiceImages(String token, long serviceId, int count) throws Exception {
        MockMultipartHttpServletRequestBuilder request = multipart("/api/services/" + serviceId + "/images");
        for (int i = 0; i < count; i++) {
            request.file(image("files", "add" + i + ".png"));
        }
        return mockMvc.perform(auth(request, token));
    }

    private ResultActions addOptionWithImages(String token, long serviceId, String name, int imageCount) throws Exception {
        MockMultipartHttpServletRequestBuilder request = multipart("/api/services/" + serviceId + "/options")
                .file(new MockMultipartFile("request", "", "application/json",
                        json(Map.of("name", name, "description", "설명", "price", 200_000, "capacity", 10)).getBytes(java.nio.charset.StandardCharsets.UTF_8)));
        for (int i = 0; i < imageCount; i++) {
            request.file(image("images", "opt" + i + ".png"));
        }
        return mockMvc.perform(auth(request, token));
    }

    private MockMultipartFile image(String partName, String filename) {
        return new MockMultipartFile(partName, filename, "image/png", ("image-" + filename + System.nanoTime()).getBytes());
    }

    private Map<String, Object> serviceBody(String title) {
        return Map.of("title", title, "description", "설명", "region", "충북 청주", "category", "PENSION");
    }

    private long createService(String token, String title) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), token).contentType(MediaType.APPLICATION_JSON)
                        .content(json(serviceBody(title))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.serviceId")).longValue();
    }

    private long addOption(String token, long serviceId, String name, int price, int capacity) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("name", name, "price", price, "capacity", capacity))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.optionId")).longValue();
    }

    private String signupAndLogin(String email) throws Exception {
        mockMvc.perform(post("/api/users/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123", "name", "통합테스트"))))
                .andExpect(status().is2xxSuccessful());
        String login = mockMvc.perform(post("/api/users/login").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(login, "$.data.token");
    }

    private MockHttpServletRequestBuilder auth(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    private String json(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }
}
