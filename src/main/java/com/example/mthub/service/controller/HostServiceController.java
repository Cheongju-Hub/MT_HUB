package com.example.mthub.service.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.service.dto.ImageOrderRequest;
import com.example.mthub.service.dto.ServiceCreateRequest;
import com.example.mthub.service.dto.ServiceOptionCreateRequest;
import com.example.mthub.service.dto.ServiceOptionDetailResponse;
import com.example.mthub.service.dto.ServiceOptionResponse;
import com.example.mthub.service.dto.ServiceResponse;
import com.example.mthub.service.service.HostServiceService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;

@RestController
@RequestMapping("/api/services")
@RequiredArgsConstructor
public class HostServiceController {

    private final HostServiceService hostServiceService;

    // ---------- 서비스 ----------

    @PostMapping(consumes = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<ApiResponse<ServiceResponse>> createService(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody ServiceCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.createService(userId, request)));
    }

    /** 서비스 등록과 사진 여러 장을 한 번에 — request 는 JSON 파트(application/json), images 는 이미지 파일 여러 개 */
    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<ServiceResponse>> createServiceWithImages(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestPart("request") ServiceCreateRequest request,
            @RequestPart(value = "images", required = false) List<MultipartFile> images) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.createService(userId, request, images)));
    }

    @GetMapping
    public ResponseEntity<ApiResponse<List<ServiceResponse>>> getServices() {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.getServices()));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<ServiceResponse>>> getMyServices(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.getMyServices(userId)));
    }

    @GetMapping("/{serviceId}")
    public ResponseEntity<ApiResponse<ServiceResponse>> getService(@PathVariable Long serviceId) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.getService(serviceId)));
    }

    @PatchMapping("/{serviceId}")
    public ResponseEntity<ApiResponse<ServiceResponse>> updateService(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @Valid @RequestBody ServiceCreateRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.updateService(userId, serviceId, request)));
    }

    @DeleteMapping("/{serviceId}")
    public ResponseEntity<ApiResponse<Void>> deleteService(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId) {
        hostServiceService.deleteService(userId, serviceId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    // ---------- 서비스 사진 ----------

    /** 사진을 여러 장 추가한다 (기존 사진 뒤에 붙는다, 서비스당 최대 10장). 파트 이름은 images (files 도 받는다) */
    @PostMapping(value = "/{serviceId}/images", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<ServiceResponse>> addServiceImages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @RequestParam(value = "images", required = false) List<MultipartFile> images,
            @RequestParam(value = "files", required = false) List<MultipartFile> files) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addServiceImages(userId, serviceId, merge(images, files))));
    }

    @DeleteMapping("/{serviceId}/images/{imageId}")
    public ResponseEntity<ApiResponse<ServiceResponse>> deleteServiceImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long imageId) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.deleteServiceImage(userId, serviceId, imageId)));
    }

    /** 사진 순서 변경 — 맨 앞 사진이 대표 사진이 된다 */
    @PutMapping("/{serviceId}/images/order")
    public ResponseEntity<ApiResponse<ServiceResponse>> reorderServiceImages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @Valid @RequestBody ImageOrderRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(
                hostServiceService.reorderServiceImages(userId, serviceId, request.imageIds())));
    }

    /** (기존) 사진 한 장으로 대표 사진 교체 — 여러 장은 /images 를 사용 */
    @PostMapping(value = "/{serviceId}/image", consumes = "multipart/form-data")
    public ResponseEntity<ApiResponse<ServiceResponse>> uploadServiceImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @RequestParam("file") MultipartFile file) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.uploadServiceImage(userId, serviceId, file)));
    }

    // ---------- 옵션 ----------

    @PostMapping(value = "/{serviceId}/options", consumes = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> addOption(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @Valid @RequestBody ServiceOptionCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addOption(userId, serviceId, request)));
    }

    /** 옵션 등록과 사진 여러 장을 한 번에 — request 는 JSON 파트(application/json), images 는 이미지 파일 여러 개 */
    @PostMapping(value = "/{serviceId}/options", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> addOptionWithImages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @Valid @RequestPart("request") ServiceOptionCreateRequest request,
            @RequestPart(value = "images", required = false) List<MultipartFile> images) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addOption(userId, serviceId, request, images)));
    }

    /** 옵션 정보 수정 — 이름, 설명, 가격, 최대 인원, 기준 인원, 편의시설을 새 값으로 바꾼다 (사진은 그대로) */
    @PatchMapping("/{serviceId}/options/{optionId}")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> updateOption(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @Valid @RequestBody ServiceOptionCreateRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.updateOption(userId, serviceId, optionId, request)));
    }

    /** 옵션 상세 페이지 — 옵션 정보와 사진, 서비스 요약, 이미 예약된 기간, 같은 서비스의 다른 옵션 */
    @GetMapping("/{serviceId}/options/{optionId}")
    public ResponseEntity<ApiResponse<ServiceOptionDetailResponse>> getOptionDetail(
            @PathVariable Long serviceId,
            @PathVariable Long optionId) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.getOptionDetail(serviceId, optionId)));
    }

    @DeleteMapping("/{serviceId}/options/{optionId}")
    public ResponseEntity<ApiResponse<Void>> deleteOption(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId) {
        hostServiceService.deleteOption(userId, serviceId, optionId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    // ---------- 옵션 사진 ----------

    /** 옵션 사진을 여러 장 추가한다. 파트 이름은 images (files 도 받는다) */
    @PostMapping(value = "/{serviceId}/options/{optionId}/images", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> addOptionImages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @RequestParam(value = "images", required = false) List<MultipartFile> images,
            @RequestParam(value = "files", required = false) List<MultipartFile> files) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addOptionImages(userId, serviceId, optionId, merge(images, files))));
    }

    @DeleteMapping("/{serviceId}/options/{optionId}/images/{imageId}")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> deleteOptionImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @PathVariable Long imageId) {
        return ResponseEntity.ok(ApiResponse.ok(
                hostServiceService.deleteOptionImage(userId, serviceId, optionId, imageId)));
    }

    @PutMapping("/{serviceId}/options/{optionId}/images/order")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> reorderOptionImages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @Valid @RequestBody ImageOrderRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(
                hostServiceService.reorderOptionImages(userId, serviceId, optionId, request.imageIds())));
    }

    /** (기존) 사진 한 장으로 옵션 대표 사진 교체 — 여러 장은 /images 를 사용 */
    @PostMapping(value = "/{serviceId}/options/{optionId}/image", consumes = "multipart/form-data")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> uploadOptionImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @RequestParam("file") MultipartFile file) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.uploadOptionImage(userId, serviceId, optionId, file)));
    }

    // 파트 이름을 images 로 보내도 files 로 보내도 받는다 (둘 다 보내면 합친다)
    private static List<MultipartFile> merge(List<MultipartFile> images, List<MultipartFile> files) {
        List<MultipartFile> all = new java.util.ArrayList<>();
        if (images != null) all.addAll(images);
        if (files != null) all.addAll(files);
        return all;
    }
}
