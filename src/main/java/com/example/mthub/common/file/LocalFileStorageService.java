package com.example.mthub.common.file;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.UUID;

// ✅ 로컬 디스크 저장 — 기본값. 컨테이너 재배포 시 파일이 사라지므로 클라우드에서 장기 운영할 땐 S3로 전환할 것
@Slf4j
@Service
@ConditionalOnProperty(name = "file.storage-type", havingValue = "local", matchIfMissing = true)
public class LocalFileStorageService implements FileStorageService {

    @Value("${file.upload-dir}")
    private String uploadDir;

    @Value("${file.base-url}")
    private String baseUrl;

    @Override
    public String store(MultipartFile file) {
        String ext = ImageFileRules.validate(file);

        String filename = UUID.randomUUID() + "." + ext;
        try {
            Path dir = Paths.get(uploadDir);
            Files.createDirectories(dir);
            Path target = dir.resolve(filename);
            file.transferTo(target);
        } catch (IOException e) {
            throw new CustomException(ErrorCode.FILE_UPLOAD_FAILED);
        }

        return baseUrl + "/" + filename;
    }

    @Override
    public void delete(String url) {
        String prefix = baseUrl + "/";
        if (url == null || !url.startsWith(prefix)) {
            return;
        }
        String name = url.substring(prefix.length());
        // 저장할 때 만든 파일 이름(UUID.확장자)만 지운다 — 경로를 거슬러 올라가는 값은 무시
        if (name.isBlank() || name.contains("/") || name.contains("\\") || name.contains("..")) {
            return;
        }
        try {
            Files.deleteIfExists(Paths.get(uploadDir).resolve(name));
        } catch (IOException e) {
            log.warn("파일 삭제 실패(무시): {}", name, e);
        }
    }
}
