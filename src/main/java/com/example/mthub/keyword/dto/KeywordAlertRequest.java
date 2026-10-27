package com.example.mthub.keyword.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.Getter;
import lombok.NoArgsConstructor;

@Getter
@NoArgsConstructor
public class KeywordAlertRequest {

    @NotBlank(message = "키워드를 입력해 주세요.")
    @Size(max = 30, message = "키워드는 30자 이하로 입력해 주세요.")
    private String keyword;
}
