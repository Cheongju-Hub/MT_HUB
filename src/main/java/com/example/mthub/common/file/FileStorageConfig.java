package com.example.mthub.common.file;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

// ✅ 로컬 디스크에 저장된 파일을 정적 리소스로 서빙 — S3 사용 시(file.storage-type=s3)엔
// 파일이 S3/CloudFront에서 직접 서빙되므로 이 핸들러 자체가 불필요함
@Configuration
@ConditionalOnProperty(name = "file.storage-type", havingValue = "local", matchIfMissing = true)
public class FileStorageConfig implements WebMvcConfigurer {

    @Value("${file.upload-dir}")
    private String uploadDir;

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry registry) {
        registry.addResourceHandler("/files/services/**")
                .addResourceLocations("file:" + uploadDir + "/");
    }
}
