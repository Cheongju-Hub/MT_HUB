package com.example.mthub.service.dto;

import jakarta.validation.constraints.NotEmpty;

import java.util.List;

/** 사진 순서 변경 — 현재 등록된 사진 번호를 전부, 원하는 순서대로 보낸다 (맨 앞이 대표 사진) */
public record ImageOrderRequest(@NotEmpty List<Long> imageIds) {
}
