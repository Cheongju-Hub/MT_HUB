package com.example.mthub.common.file;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import org.springframework.util.StringUtils;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;

/** 업로드할 수 있는 이미지 파일 규칙 — 저장소(로컬/S3)와 여러 장 업로드 사전 검사가 같은 규칙을 쓴다 */
public final class ImageFileRules {

    private static final List<String> ALLOWED_EXTENSIONS = List.of("jpg", "jpeg", "png", "webp", "gif");

    private ImageFileRules() {
    }

    /** 비어 있거나 허용하지 않는 형식이면 예외. 통과하면 소문자 확장자를 돌려준다 */
    public static String validate(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new CustomException(ErrorCode.INVALID_INPUT);
        }
        String original = StringUtils.cleanPath(file.getOriginalFilename() != null ? file.getOriginalFilename() : "");
        String ext = original.contains(".") ? original.substring(original.lastIndexOf('.') + 1).toLowerCase() : "";
        if (!ALLOWED_EXTENSIONS.contains(ext)) {
            throw new CustomException(ErrorCode.UNSUPPORTED_FILE_TYPE);
        }
        return ext;
    }
}
