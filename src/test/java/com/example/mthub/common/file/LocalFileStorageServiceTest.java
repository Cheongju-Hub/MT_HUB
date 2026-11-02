package com.example.mthub.common.file;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;

import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class LocalFileStorageServiceTest {

    private static final String BASE_URL = "http://localhost:8080/files/services";

    @TempDir Path uploadDir;

    private LocalFileStorageService storage;

    @BeforeEach
    void setUp() {
        storage = new LocalFileStorageService();
        ReflectionTestUtils.setField(storage, "uploadDir", uploadDir.toString());
        ReflectionTestUtils.setField(storage, "baseUrl", BASE_URL);
    }

    @Test
    void 저장한_파일은_주소로_지울_수_있다() throws Exception {
        String url = storage.store(new MockMultipartFile("file", "a.png", "image/png", "x".getBytes()));
        Path stored = uploadDir.resolve(url.substring(BASE_URL.length() + 1));
        assertThat(stored).exists();

        storage.delete(url);

        assertThat(stored).doesNotExist();
    }

    @Test
    void 이미_없거나_우리_주소가_아니면_아무것도_하지_않는다() {
        storage.delete("http://localhost:8080/files/services/not-there.png");
        storage.delete("https://other.example.com/a.png");
        storage.delete(null);
        storage.delete("");
    }

    @Test
    void 경로를_거슬러_올라가는_주소로_다른_파일을_지울_수_없다() throws Exception {
        Path outside = Files.createTempFile("keep-me", ".txt");
        try {
            storage.delete(BASE_URL + "/../" + outside.getFileName());
            storage.delete(BASE_URL + "/..\\" + outside.getFileName());

            assertThat(outside).exists();
        } finally {
            Files.deleteIfExists(outside);
        }
    }

    @Test
    void 허용하지_않는_형식은_저장하지_않는다() {
        assertThatThrownBy(() -> storage.store(new MockMultipartFile("file", "a.exe", "application/octet-stream", "x".getBytes())))
                .isInstanceOfSatisfying(CustomException.class,
                        e -> assertThat(e.getErrorCode()).isEqualTo(ErrorCode.UNSUPPORTED_FILE_TYPE));
        assertThatThrownBy(() -> storage.store(new MockMultipartFile("file", "a.png", "image/png", new byte[0])))
                .isInstanceOf(CustomException.class);
    }
}
