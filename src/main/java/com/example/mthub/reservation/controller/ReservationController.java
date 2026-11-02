package com.example.mthub.reservation.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.reservation.dto.RefundPreviewResponse;
import com.example.mthub.reservation.dto.ReservationCancelRequest;
import com.example.mthub.reservation.dto.ReservationCreateRequest;
import com.example.mthub.reservation.dto.ReservationResponse;
import com.example.mthub.reservation.service.ReservationService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/reservations")
@RequiredArgsConstructor
public class ReservationController {

    private final ReservationService reservationService;

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<ReservationResponse>>> getMyReservations(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.getMyReservations(userId)));
    }

    @GetMapping("/host/me")
    public ResponseEntity<ApiResponse<List<ReservationResponse>>> getHostReservations(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.getHostReservations(userId)));
    }

    @GetMapping("/{reservationId}")
    public ResponseEntity<ApiResponse<ReservationResponse>> getReservation(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long reservationId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.getReservation(userId, reservationId)));
    }

    @PostMapping
    public ResponseEntity<ApiResponse<ReservationResponse>> createReservation(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody ReservationCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(reservationService.createReservation(userId, request)));
    }

    @PatchMapping("/{reservationId}/confirm")
    public ResponseEntity<ApiResponse<ReservationResponse>> confirmReservation(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long reservationId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.confirmReservation(userId, reservationId)));
    }

    @PatchMapping("/{reservationId}/pay")
    public ResponseEntity<ApiResponse<ReservationResponse>> payReservation(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long reservationId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.payReservation(userId, reservationId)));
    }

    // 취소하면 얼마가 환불되는지 미리 보여준다 (취소 버튼을 누르기 전 확인 화면용)
    @GetMapping("/{reservationId}/refund-preview")
    public ResponseEntity<ApiResponse<RefundPreviewResponse>> getRefundPreview(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long reservationId) {
        return ResponseEntity.ok(ApiResponse.ok(reservationService.getRefundPreview(userId, reservationId)));
    }

    @PatchMapping("/{reservationId}/cancel")
    public ResponseEntity<ApiResponse<ReservationResponse>> cancelReservation(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long reservationId,
            @RequestBody(required = false) ReservationCancelRequest request) {
        String reason = request != null ? request.getReason() : null;
        return ResponseEntity.ok(ApiResponse.ok(reservationService.cancelReservation(userId, reservationId, reason)));
    }
}
