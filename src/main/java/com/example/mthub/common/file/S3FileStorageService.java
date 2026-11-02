package com.example.mthub.common.file;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;
import org.springframework.web.multipart.MultipartFile;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.DeleteObjectRequest;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;

import java.io.IOException;
import java.util.UUID;

// ✅ S3 저장 — file.storage-type=s3 로 전환 시 활성화
// 자격증명은 하드코딩하지 않음: AWS SDK 기본 자격증명 체인(환경변수 또는, ECS/App Runner처럼
// AWS 컴퓨트에서 실행 중이면 첨부된 IAM 역할)을 그대로 사용
@Slf4j
@Service
@ConditionalOnProperty(name = "file.storage-type", havingValue = "s3")
public class S3FileStorageService implements FileStorageService {

    @Value("${file.s3.bucket}")
    private String bucket;

    @Value("${file.s3.region}")
    private String region;

    // ✅ CloudFront 등을 앞단에 뒀다면 그 도메인으로 지정, 비워두면 S3 버추얼호스트 URL을 그대로 사용
    @Value("${file.s3.public-base-url:}")
    private String baseUrlOverride;

    private S3Client client() {
        return S3Client.builder().region(Region.of(region)).build();
    }

    private String baseUrl() {
        return StringUtils.hasText(baseUrlOverride)
                ? baseUrlOverride
                : "https://" + bucket + ".s3." + region + ".amazonaws.com";
    }

    @Override
    public String store(MultipartFile file) {
        String ext = ImageFileRules.validate(file);

        String key = UUID.randomUUID() + "." + ext;
        try {
            client().putObject(
                    PutObjectRequest.builder()
                            .bucket(bucket)
                            .key(key)
                            .contentType(file.getContentType())
                            .build(),
                    RequestBody.fromInputStream(file.getInputStream(), file.getSize())
            );
        } catch (IOException e) {
            throw new CustomException(ErrorCode.FILE_UPLOAD_FAILED);
        }

        return baseUrl() + "/" + key;
    }

    @Override
    public void delete(String url) {
        String prefix = baseUrl() + "/";
        if (url == null || !url.startsWith(prefix)) {
            return;
        }
        String key = url.substring(prefix.length());
        if (key.isBlank() || key.contains("/") || key.contains("..")) {
            return;
        }
        try {
            client().deleteObject(DeleteObjectRequest.builder().bucket(bucket).key(key).build());
        } catch (Exception e) {
            log.warn("S3 파일 삭제 실패(무시): {}", key, e);
        }
    }
}
