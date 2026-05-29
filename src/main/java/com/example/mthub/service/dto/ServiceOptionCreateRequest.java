package com.example.mthub.service.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Getter;

@Getter
public class ServiceOptionCreateRequest {

    @NotBlank
    private String name;

    private String description;

    @NotNull
    private Integer price;
}
