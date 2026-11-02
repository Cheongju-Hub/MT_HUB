package com.example.mthub.payment.gateway;

import com.example.mthub.payment.entity.PayMethod;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Map;

/**
 * 토스페이먼츠 연동 (결제 승인 /v1/payments/confirm, 결제 취소 /v1/payments/{paymentKey}/cancel).
 * 인증은 시크릿 키를 Basic 인증으로 보낸다 — 시크릿 키는 서버에만 있어야 하고 프론트/저장소/로그에 노출하면 안 된다.
 * 테스트 키(test_...)로는 실제 돈이 빠져나가지 않는다.
 */
@Slf4j
@Component
@ConditionalOnProperty(name = "payment.provider", havingValue = "toss")
public class TossPaymentGateway implements PaymentGateway {

    static final String PROVIDER = "TOSS";
    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final String clientKey;
    private final String secretKey;
    private final RestClient restClient;

    // 생성자가 둘이라 스프링이 쓸 생성자를 @Autowired 로 지정해야 한다
    @Autowired
    public TossPaymentGateway(@Value("${toss.client-key:}") String clientKey,
                              @Value("${toss.secret-key:}") String secretKey,
                              @Value("${toss.base-url:https://api.tosspayments.com}") String baseUrl) {
        this(clientKey, secretKey, buildRestClient(secretKey, baseUrl));
    }

    // 테스트에서 가짜 PG 서버를 붙인 RestClient 를 넣기 위한 생성자
    TossPaymentGateway(String clientKey, String secretKey, RestClient restClient) {
        if (clientKey == null || clientKey.isBlank() || secretKey == null || secretKey.isBlank()) {
            // 키 없이 토스를 고른 상태로 뜨면 결제가 전부 실패한다 — mock 으로 조용히 넘어가지 않고 기동 단계에서 막는다
            throw new IllegalStateException("payment.provider=toss 에는 TOSS_CLIENT_KEY, TOSS_SECRET_KEY 가 모두 필요합니다.");
        }
        if (!secretKey.startsWith("test_")) {
            log.warn("토스페이먼츠 시크릿 키가 테스트 키(test_...)가 아닙니다. 실제 결제가 청구됩니다.");
        }
        this.clientKey = clientKey;
        this.secretKey = secretKey;
        this.restClient = restClient;
    }

    private static RestClient buildRestClient(String secretKey, String baseUrl) {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(5_000);
        factory.setReadTimeout(15_000);
        return restClientBuilder(secretKey, baseUrl).requestFactory(factory).build();
    }

    // 시크릿 키 + ":" 를 base64 로 인코딩해서 Basic 인증 헤더로 보낸다 (테스트에서도 같은 설정으로 가짜 PG 서버를 붙인다)
    static RestClient.Builder restClientBuilder(String secretKey, String baseUrl) {
        String basic = Base64.getEncoder().encodeToString((secretKey + ":").getBytes(StandardCharsets.UTF_8));
        return RestClient.builder()
                .baseUrl(baseUrl)
                .defaultHeader(HttpHeaders.AUTHORIZATION, "Basic " + basic);
    }

    @Override
    public String provider() {
        return PROVIDER;
    }

    @Override
    public String clientKey() {
        return clientKey;
    }

    // 사용자마다 항상 같은 값이면서 남이 추측할 수 없도록, 시크릿 키로 서명한 값을 쓴다 (토스는 이메일처럼 추측 가능한 값을 금지)
    @Override
    public String customerKey(Long userId) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(secretKey.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            byte[] digest = mac.doFinal(("customer:" + userId).getBytes(StandardCharsets.UTF_8));
            return "cust_" + HexFormat.of().formatHex(digest).substring(0, 32);
        } catch (Exception e) {
            throw new IllegalStateException("customerKey 생성에 실패했습니다.", e);
        }
    }

    @Override
    public PgApproval approve(String paymentKey, String orderId, int amount) {
        Map<String, Object> body = Map.of("paymentKey", paymentKey, "orderId", orderId, "amount", amount);
        JsonNode response = call(() -> restClient.post()
                .uri("/v1/payments/confirm")
                .header("Idempotency-Key", "confirm-" + orderId) // 응답을 못 받고 재시도해도 한 번만 승인된다
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .retrieve()
                .body(String.class));

        // 가상계좌 입금 대기 등 "승인 완료(DONE)"가 아니면 돈이 들어온 것이 아니다 — 지원하지 않는 결제로 거절
        String status = response.path("status").asText("");
        if (!"DONE".equals(status)) {
            throw new PaymentGatewayException("UNSUPPORTED_PAYMENT_STATUS",
                    "지원하지 않는 결제 방식이에요. 다른 결제 수단을 선택해 주세요.", 400, false);
        }
        int totalAmount = response.path("totalAmount").asInt(amount);
        MethodInfo method = mapMethod(response);
        return new PgApproval(
                response.path("paymentKey").asText(paymentKey),
                totalAmount,
                method.method(),
                method.detail(),
                response.path("receipt").path("url").asText(null),
                parseApprovedAt(response.path("approvedAt").asText(null)));
    }

    @Override
    public void cancel(String paymentKey, int cancelAmount, String reason, String idempotencyKey) {
        Map<String, Object> body = Map.of("cancelReason", reason, "cancelAmount", cancelAmount);
        try {
            call(() -> restClient.post()
                    .uri("/v1/payments/{paymentKey}/cancel", paymentKey)
                    .header("Idempotency-Key", idempotencyKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(body)
                    .retrieve()
                    .body(String.class));
        } catch (PaymentGatewayException e) {
            // 이미 취소된 결제를 다시 취소하려는 경우(재시도) — 원하던 상태이므로 성공으로 본다
            if ("ALREADY_CANCELED_PAYMENT".equals(e.getCode())) {
                log.info("이미 취소된 결제입니다. paymentKey={}", paymentKey);
                return;
            }
            throw e;
        }
    }

    // ---------- 응답 해석 ----------

    record MethodInfo(PayMethod method, String detail) {
    }

    /** 토스가 알려준 결제 수단을 우리 결제 수단으로 바꾼다 (모르는 수단이면 null — 기존 값을 유지) */
    static MethodInfo mapMethod(JsonNode response) {
        String method = response.path("method").asText("");
        switch (method) {
            case "카드": {
                int months = response.path("card").path("installmentPlanMonths").asInt(0);
                return new MethodInfo(PayMethod.CARD, "카드 · " + (months < 2 ? "일시불" : months + "개월"));
            }
            case "간편결제": {
                String provider = response.path("easyPay").path("provider").asText("");
                PayMethod mapped = switch (provider) {
                    case "카카오페이" -> PayMethod.KAKAOPAY;
                    case "네이버페이" -> PayMethod.NAVERPAY;
                    case "토스페이" -> PayMethod.TOSSPAY;
                    default -> null;
                };
                return new MethodInfo(mapped, provider.isBlank() ? "간편결제" : provider);
            }
            case "계좌이체":
                return new MethodInfo(PayMethod.TRANSFER, PayMethod.TRANSFER.getLabel());
            case "휴대폰":
                return new MethodInfo(PayMethod.MOBILE, PayMethod.MOBILE.getLabel());
            default:
                return new MethodInfo(null, null);
        }
    }

    // 토스는 "2026-11-10T14:05:30+09:00" 형태로 준다 — 서버 시간대의 시각으로 바꿔 저장
    static LocalDateTime parseApprovedAt(String value) {
        if (value == null || value.isBlank()) {
            return LocalDateTime.now();
        }
        try {
            return OffsetDateTime.parse(value).atZoneSameInstant(ZoneId.systemDefault()).toLocalDateTime();
        } catch (Exception e) {
            return LocalDateTime.now();
        }
    }

    // ---------- 호출 공통 ----------

    private JsonNode call(java.util.function.Supplier<String> request) {
        try {
            String body = request.get();
            return MAPPER.readTree(body == null ? "{}" : body);
        } catch (RestClientResponseException e) {
            throw toGatewayException(e);
        } catch (ResourceAccessException e) {
            // 연결/응답 시간 초과 — 승인됐는지 알 수 없는 상태. 같은 Idempotency-Key 로 다시 시도하면 안전하다
            log.warn("토스페이먼츠 호출 시간 초과 또는 연결 실패: {}", e.getMessage());
            throw new PaymentGatewayException("PG_UNREACHABLE", "결제사와 연결하지 못했어요.", 503, true);
        } catch (PaymentGatewayException e) {
            throw e;
        } catch (Exception e) {
            log.warn("토스페이먼츠 응답 해석 실패: {}", e.toString());
            throw new PaymentGatewayException("PG_BAD_RESPONSE", "결제사 응답을 해석하지 못했어요.", 502, true);
        }
    }

    private PaymentGatewayException toGatewayException(RestClientResponseException e) {
        String code = "PG_ERROR";
        String message = "결제사에서 요청을 처리하지 못했어요.";
        try {
            JsonNode error = MAPPER.readTree(e.getResponseBodyAsString());
            code = error.path("code").asText(code);
            message = error.path("message").asText(message);
        } catch (Exception ignored) {
            // 오류 본문이 JSON 이 아니면 기본 문구를 쓴다
        }
        int status = e.getStatusCode().value();
        // 키는 로그에 남기지 않는다 (code/message 만)
        log.warn("토스페이먼츠 오류 응답: status={} code={} message={}", status, code, message);
        return new PaymentGatewayException(code, message, status, status >= 500);
    }
}
