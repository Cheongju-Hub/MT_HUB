package com.example.mthub.service.dto;

import com.example.mthub.post.entity.PostCategory;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Getter;

@Getter
public class ServiceCreateRequest {

    @NotBlank
    private String title;

    private String description;

    private String region;

    @NotNull
    private PostCategory category;
}
