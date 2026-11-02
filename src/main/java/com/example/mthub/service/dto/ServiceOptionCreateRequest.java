package com.example.mthub.service.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Getter;

import java.util.List;

@Getter
public class ServiceOptionCreateRequest {

    @NotBlank
    private String name;

    private String description;

    @NotNull
    @Min(1)
    private Integer price;

    @NotNull
    @Min(1)
    private Integer capacity;

    // 기준 인원 (선택) — 최대 인원(capacity)보다 클 수 없다
    @Min(1)
    private Integer baseCapacity;

    // 편의시설 (선택, 최대 20개, 하나당 30자 이하) — 앞뒤 공백과 중복은 서버가 정리한다
    @Size(max = 20, message = "편의시설은 최대 20개까지 입력할 수 있어요.")
    private List<@Size(max = 30, message = "편의시설 이름은 30자 이하로 입력해 주세요.") String> amenities;
}
