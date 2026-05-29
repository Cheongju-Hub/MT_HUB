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
            @PathVariable Long serviceId,
            @Valid @RequestBody ServiceOptionCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(hostServiceService.addOption(serviceId, request)));
    }
}
