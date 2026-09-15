package com.example.mthub.quote.dto;

import com.example.mthub.quote.entity.Quote;
import com.example.mthub.quote.entity.QuoteStatus;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class QuoteResponse {

    private final Long quoteId;
    private final Long postId;
    private final String postTitle;
    private final Long hostId;
    private final String hostName;
    private final Integer price;
    private final String description;
    private final QuoteStatus status;
    private final LocalDateTime createdAt;
    private final LocalDateTime updatedAt;

    public QuoteResponse(Quote quote) {
        this.quoteId = quote.getQuoteId();
        this.postId = quote.getPost().getPostId();
        this.postTitle = quote.getPost().getTitle();
        this.hostId = quote.getHost().getUserId();
        this.hostName = quote.getHost().getName();
        this.price = quote.getPrice();
        this.description = quote.getDescription();
        this.status = quote.getStatus();
        this.createdAt = quote.getCreatedAt();
        this.updatedAt = quote.getUpdatedAt();
    }
}
