package com.example.mthub.common.file;

import org.springframework.web.multipart.MultipartFile;

// ✅ 저장소 구현체는 file.storage-type 설정값으로 전환 (local 기본값 / s3)
// — 호출부(HostServiceService 등)는 이 인터페이스에만 의존하므로 구현 교체 시 영향 없음
public interface FileStorageService {
    String store(MultipartFile file);

    /** 저장된 파일을 지운다. 우리 저장소의 주소가 아니거나 이미 없으면 아무것도 하지 않는다 (실패해도 예외를 던지지 않음) */
    void delete(String url);

    /** 저장하기 전에 형식만 미리 검사한다 — 여러 장을 올릴 때 일부만 저장되는 일을 막는다 */
    default void validate(MultipartFile file) {
        ImageFileRules.validate(file);
    }
}
