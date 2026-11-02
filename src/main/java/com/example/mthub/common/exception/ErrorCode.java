package com.example.mthub.common.exception;

import lombok.Getter;
import org.springframework.http.HttpStatus;

@Getter
public enum ErrorCode {

    // 공통
    INVALID_INPUT(HttpStatus.BAD_REQUEST, "잘못된 입력입니다."),
    UNAUTHORIZED(HttpStatus.UNAUTHORIZED, "인증이 필요합니다."),
    FORBIDDEN(HttpStatus.FORBIDDEN, "접근 권한이 없습니다."),
    NOT_FOUND(HttpStatus.NOT_FOUND, "리소스를 찾을 수 없습니다."),
    DUPLICATE(HttpStatus.CONFLICT, "이미 존재하는 데이터입니다."),

    // User
    USER_NOT_FOUND(HttpStatus.NOT_FOUND, "사용자를 찾을 수 없습니다."),
    EMAIL_ALREADY_EXISTS(HttpStatus.CONFLICT, "이미 사용 중인 이메일입니다."),
    INVALID_PASSWORD(HttpStatus.BAD_REQUEST, "비밀번호가 올바르지 않습니다."),
    INVALID_CREDENTIALS(HttpStatus.UNAUTHORIZED, "이메일 또는 비밀번호가 올바르지 않아요."),
    TOO_MANY_LOGIN_ATTEMPTS(HttpStatus.TOO_MANY_REQUESTS, "로그인 시도가 너무 많아요. 잠시 후 다시 시도해 주세요."),
    TOO_MANY_REQUESTS(HttpStatus.TOO_MANY_REQUESTS, "요청이 너무 많아요. 잠시 후 다시 시도해 주세요."),
    INVALID_REFRESH_TOKEN(HttpStatus.UNAUTHORIZED, "로그인이 만료됐어요. 다시 로그인해 주세요."),

    // Post
    POST_NOT_FOUND(HttpStatus.NOT_FOUND, "포스트를 찾을 수 없습니다."),
    POST_ALREADY_CLOSED(HttpStatus.BAD_REQUEST, "이미 마감된 포스트입니다."),
    POST_NOT_OWNER(HttpStatus.FORBIDDEN, "포스트 작성자만 수행할 수 있습니다."),

    // Quote
    QUOTE_NOT_FOUND(HttpStatus.NOT_FOUND, "견적을 찾을 수 없습니다."),
    QUOTE_NOT_PENDING(HttpStatus.BAD_REQUEST, "대기 중인 견적만 처리할 수 있습니다."),
    QUOTE_ALREADY_EXISTS(HttpStatus.CONFLICT, "이미 견적을 제출했습니다."),

    // Chatroom
    CHATROOM_NOT_FOUND(HttpStatus.NOT_FOUND, "채팅방을 찾을 수 없습니다."),
    CHATROOM_NOT_PARTICIPANT(HttpStatus.FORBIDDEN, "채팅방 참여자만 접근할 수 있습니다."),

    // Service
    SERVICE_NOT_FOUND(HttpStatus.NOT_FOUND, "서비스를 찾을 수 없습니다."),
    SERVICE_OPTION_NOT_FOUND(HttpStatus.NOT_FOUND, "서비스 옵션을 찾을 수 없습니다."),
    SERVICE_HAS_RESERVATION(HttpStatus.CONFLICT, "예약이 존재하는 서비스는 삭제할 수 없습니다."),

    // Reservation
    RESERVATION_NOT_FOUND(HttpStatus.NOT_FOUND, "예약을 찾을 수 없습니다."),
    RESERVATION_NOT_PENDING(HttpStatus.BAD_REQUEST, "대기 중인 예약만 처리할 수 있습니다."),
    RESERVATION_ALREADY_PAID(HttpStatus.CONFLICT, "이미 결제된 예약입니다."),
    RESERVATION_NOT_CONFIRMED(HttpStatus.BAD_REQUEST, "확정된 예약만 리뷰를 작성할 수 있습니다."),
    HEADCOUNT_EXCEEDS_CAPACITY(HttpStatus.BAD_REQUEST, "인원이 옵션의 최대 수용 인원을 초과합니다."),

    // Review
    REVIEW_NOT_FOUND(HttpStatus.NOT_FOUND, "리뷰를 찾을 수 없습니다."),
    REVIEW_ALREADY_EXISTS(HttpStatus.CONFLICT, "이미 리뷰를 작성했습니다."),

    // KeywordAlert
    KEYWORD_ALERT_TOO_SHORT(HttpStatus.BAD_REQUEST, "키워드는 2자 이상 입력해 주세요."),
    KEYWORD_ALERT_DUPLICATE(HttpStatus.CONFLICT, "이미 등록한 키워드입니다."),
    KEYWORD_ALERT_LIMIT(HttpStatus.BAD_REQUEST, "키워드는 최대 10개까지 등록할 수 있습니다."),

    // OAuth
    UNSUPPORTED_OAUTH_PROVIDER(HttpStatus.BAD_REQUEST, "지원하지 않는 소셜 로그인입니다."),
    OAUTH_LOGIN_FAILED(HttpStatus.BAD_REQUEST, "소셜 로그인에 실패했습니다."),

    // File
    UNSUPPORTED_FILE_TYPE(HttpStatus.BAD_REQUEST, "지원하지 않는 파일 형식입니다."),
    FILE_UPLOAD_FAILED(HttpStatus.INTERNAL_SERVER_ERROR, "파일 업로드에 실패했습니다."),
    OPTION_BASE_CAPACITY_INVALID(HttpStatus.BAD_REQUEST, "기준 인원은 최대 인원보다 클 수 없어요."),
    OPTION_PRICE_LOCKED(HttpStatus.CONFLICT, "예약이 있는 옵션은 가격을 바꿀 수 없어요."),
    OPTION_CAPACITY_TOO_SMALL(HttpStatus.CONFLICT, "이미 예약된 인원보다 최대 인원을 작게 줄일 수 없어요."),
    IMAGE_REQUIRED(HttpStatus.BAD_REQUEST, "사진을 선택해 주세요."),
    IMAGE_LIMIT_EXCEEDED(HttpStatus.BAD_REQUEST, "사진은 최대 10장까지 등록할 수 있어요."),
    IMAGE_NOT_FOUND(HttpStatus.NOT_FOUND, "사진을 찾을 수 없어요."),
    IMAGE_ORDER_INVALID(HttpStatus.BAD_REQUEST, "사진 순서 목록이 현재 등록된 사진과 맞지 않아요."),

    // Matching
    MATCH_REQUEST_NOT_FOUND(HttpStatus.NOT_FOUND, "매칭 요청을 찾을 수 없습니다."),
    MATCH_REQUEST_NOT_OWNER(HttpStatus.FORBIDDEN, "본인이 요청한 매칭만 사용할 수 있습니다."),
    MATCH_PARSE_FAILED(HttpStatus.SERVICE_UNAVAILABLE, "조건 분석에 실패했습니다. 잠시 후 다시 시도해주세요."),

    // 예약 취소
    RESERVATION_ALREADY_CANCELLED(HttpStatus.CONFLICT, "이미 취소된 예약이에요."),
    RESERVATION_ALREADY_STARTED(HttpStatus.BAD_REQUEST, "이용이 시작된 예약은 취소할 수 없어요."),

    // 결제
    PAYMENT_NOT_FOUND(HttpStatus.NOT_FOUND, "결제 정보를 찾을 수 없어요."),
    PAYMENT_AMOUNT_MISMATCH(HttpStatus.BAD_REQUEST, "결제 금액이 달라졌어요. 예약 내역을 다시 확인해 주세요."),
    PAYMENT_RESERVATION_CANCELLED(HttpStatus.BAD_REQUEST, "취소된 예약은 결제할 수 없어요."),
    PAYMENT_KEY_REQUIRED(HttpStatus.BAD_REQUEST, "결제 인증 정보가 없어요. 결제창에서 다시 결제해 주세요."),
    PAYMENT_PG_REJECTED(HttpStatus.BAD_REQUEST, "결제 승인에 실패했어요."),
    PAYMENT_PG_UNAVAILABLE(HttpStatus.BAD_GATEWAY, "결제사와 연결이 원활하지 않아요. 잠시 후 다시 시도해 주세요."),
    PAYMENT_REFUND_FAILED(HttpStatus.BAD_GATEWAY, "환불 처리에 실패했어요. 예약은 취소되지 않았으니 잠시 후 다시 시도해 주세요."),

    // 한도
    MATCH_RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS, "요청이 너무 많아요. 잠시 후 다시 시도해 주세요.");

    private final HttpStatus status;
    private final String message;

    ErrorCode(HttpStatus status, String message) {
        this.status = status;
        this.message = message;
    }
}