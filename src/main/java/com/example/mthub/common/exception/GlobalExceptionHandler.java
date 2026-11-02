package com.example.mthub.common.exception;

import com.example.mthub.common.ApiResponse;
import com.fasterxml.jackson.databind.exc.InvalidFormatException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@Slf4j
@RestControllerAdvice
public class GlobalExceptionHandler {

    @ExceptionHandler(CustomException.class)
    public ResponseEntity<ApiResponse<Void>> handleCustomException(CustomException e) {
        log.warn("CustomException: {}", e.getMessage());
        return ResponseEntity
                .status(e.getErrorCode().getStatus())
                .body(ApiResponse.fail(e.getMessage()));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiResponse<Void>> handleValidationException(MethodArgumentNotValidException e) {
        FieldError fieldError = e.getBindingResult().getFieldErrors().get(0);
        String message = fieldError.getField() + ": " + fieldError.getDefaultMessage();
        log.warn("ValidationException: {}", message);
        return ResponseEntity
                .badRequest()
                .body(ApiResponse.fail(message));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ApiResponse<Void>> handleHttpMessageNotReadable(HttpMessageNotReadableException e) {
        String message = "잘못된 입력입니다.";
        if (e.getCause() instanceof InvalidFormatException cause && cause.getTargetType().isEnum()) {
            // 어느 필드에 어떤 값이 들어왔고 무엇이 허용되는지 알려준다 (클라이언트가 옛 enum 값을 보내는 계약 불일치를 바로 알아챌 수 있게)
            String field = cause.getPath().isEmpty() ? "" : cause.getPath().get(cause.getPath().size() - 1).getFieldName() + ": ";
            String allowed = java.util.Arrays.stream(cause.getTargetType().getEnumConstants())
                    .map(c -> ((Enum<?>) c).name())
                    .collect(java.util.stream.Collectors.joining(", "));
            message = field + "올바르지 않은 값입니다: " + cause.getValue() + " (사용 가능한 값: " + allowed + ")";
        }
        log.warn("HttpMessageNotReadableException: {}", e.getMessage());
        return ResponseEntity.badRequest().body(ApiResponse.fail(message));
    }

    // 필수 쿼리 파라미터가 빠졌을 때도 500 이 아니라 어떤 파라미터가 필요한지 알려주는 400
    @ExceptionHandler(MissingServletRequestParameterException.class)
    public ResponseEntity<ApiResponse<Void>> handleMissingParam(MissingServletRequestParameterException e) {
        log.warn("MissingServletRequestParameterException: {}", e.getMessage());
        return ResponseEntity.badRequest().body(ApiResponse.fail(e.getParameterName() + ": 필수 입력값입니다."));
    }

    // 파일/JSON 파트가 빠졌을 때(예: 사진 없이 업로드 요청)도 500 이 아니라 어떤 파트가 필요한지 알려주는 400
    @ExceptionHandler(org.springframework.web.multipart.support.MissingServletRequestPartException.class)
    public ResponseEntity<ApiResponse<Void>> handleMissingPart(
            org.springframework.web.multipart.support.MissingServletRequestPartException e) {
        log.warn("MissingServletRequestPartException: {}", e.getMessage());
        return ResponseEntity.badRequest().body(ApiResponse.fail(e.getRequestPartName() + ": 필수 입력값입니다."));
    }

    // 사진이 너무 클 때(파일 하나 10MB, 요청 전체 60MB 초과)는 413 으로 알려준다
    @ExceptionHandler(org.springframework.web.multipart.MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiResponse<Void>> handleTooLarge(org.springframework.web.multipart.MaxUploadSizeExceededException e) {
        log.warn("MaxUploadSizeExceededException: {}", e.getMessage());
        return ResponseEntity.status(org.springframework.http.HttpStatus.PAYLOAD_TOO_LARGE)
                .body(ApiResponse.fail("파일이 너무 커요. 사진은 한 장에 10MB 이하로 올려 주세요."));
    }

    // 쿼리 파라미터/경로 변수의 enum 값이 틀렸을 때도 500 이 아니라 허용 값을 알려주는 400 으로 응답
    @ExceptionHandler(MethodArgumentTypeMismatchException.class)
    public ResponseEntity<ApiResponse<Void>> handleTypeMismatch(MethodArgumentTypeMismatchException e) {
        String message = "잘못된 입력입니다.";
        Class<?> type = e.getRequiredType();
        if (type != null && type.isEnum()) {
            String allowed = java.util.Arrays.stream(type.getEnumConstants())
                    .map(c -> ((Enum<?>) c).name())
                    .collect(java.util.stream.Collectors.joining(", "));
            message = e.getName() + ": 올바르지 않은 값입니다: " + e.getValue() + " (사용 가능한 값: " + allowed + ")";
        }
        log.warn("MethodArgumentTypeMismatchException: {}", e.getMessage());
        return ResponseEntity.badRequest().body(ApiResponse.fail(message));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ApiResponse<Void>> handleException(Exception e) {
        log.error("UnhandledException: {}", e.getMessage(), e);
        return ResponseEntity
                .internalServerError()
                .body(ApiResponse.fail("서버 오류가 발생했습니다."));
    }
}