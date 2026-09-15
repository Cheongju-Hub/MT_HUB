package com.example.mthub.service.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.service.dto.ServiceCreateRequest;
import com.example.mthub.service.dto.ServiceOptionCreateRequest;
import com.example.mthub.service.dto.ServiceOptionResponse;
import com.example.mthub.service.dto.ServiceResponse;
import com.example.mthub.service.service.HostServiceService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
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

    @PostMapping
    public ResponseEntity<ApiResponse<ServiceResponse>> createService(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody ServiceCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.createService(userId, request)));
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

    @PostMapping("/{serviceId}/options")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> addOption(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @Valid @RequestBody ServiceOptionCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addOption(userId, serviceId, request)));
    }

    @DeleteMapping("/{serviceId}/options/{optionId}")
    public ResponseEntity<ApiResponse<Void>> deleteOption(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId) {
        hostServiceService.deleteOption(userId, serviceId, optionId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    @PostMapping(value = "/{serviceId}/image", consumes = "multipart/form-data")
    public ResponseEntity<ApiResponse<ServiceResponse>> uploadServiceImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @RequestParam("file") MultipartFile file) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.uploadServiceImage(userId, serviceId, file)));
    }

    @PostMapping(value = "/{serviceId}/options/{optionId}/image", consumes = "multipart/form-data")
    public ResponseEntity<ApiResponse<ServiceOptionResponse>> uploadOptionImage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId,
            @PathVariable Long optionId,
            @RequestParam("file") MultipartFile file) {
        return ResponseEntity.ok(ApiResponse.ok(hostServiceService.uploadOptionImage(userId, serviceId, optionId, file)));
    }
}
