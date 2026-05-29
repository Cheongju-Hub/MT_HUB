package com.example.mthub.quote.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.quote.dto.QuoteCreateRequest;
import com.example.mthub.quote.dto.QuoteResponse;
import com.example.mthub.quote.dto.QuoteUpdateRequest;
import com.example.mthub.quote.service.QuoteService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/quotes")
@RequiredArgsConstructor
public class QuoteController {

    private final QuoteService quoteService;

    @PostMapping
    public ResponseEntity<ApiResponse<QuoteResponse>> createQuote(
            @AuthenticationPrincipal Long userId,
            @RequestParam Long postId,
            @Valid @RequestBody QuoteCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(quoteService.createQuote(userId, postId, request)));
    }

    @GetMapping
    public ResponseEntity<ApiResponse<List<QuoteResponse>>> getQuotesByPost(
            @RequestParam Long postId) {
        return ResponseEntity.ok(ApiResponse.ok(quoteService.getQuotesByPost(postId)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<QuoteResponse>>> getMyQuotes(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(quoteService.getMyQuotes(userId)));
    }

    @PatchMapping("/{quoteId}/accept")
    public ResponseEntity<ApiResponse<QuoteResponse>> acceptQuote(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long quoteId) {
        return ResponseEntity.ok(ApiResponse.ok(quoteService.acceptQuote(userId, quoteId)));
    }

    @PatchMapping("/{quoteId}/reject")
    public ResponseEntity<ApiResponse<QuoteResponse>> rejectQuote(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long quoteId) {
        return ResponseEntity.ok(ApiResponse.ok(quoteService.rejectQuote(userId, quoteId)));
    }

    @PatchMapping("/{quoteId}")
    public ResponseEntity<ApiResponse<QuoteResponse>> updateQuote(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long quoteId,
            @Valid @RequestBody QuoteUpdateRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(quoteService.updateQuote(userId, quoteId, request)));
    }
}
