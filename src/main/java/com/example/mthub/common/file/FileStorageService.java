package com.example.mthub.common.file;

import org.springframework.web.multipart.MultipartFile;

// ✅ 저장소 구현체는 file.storage-type 설정값으로 전환 (local 기본값 / s3)
// — 호출부(HostServiceService 등)는 이 인터페이스에만 의존하므로 구현 교체 시 영향 없음
public interface FileStorageService {
    String store(MultipartFile file);
}
