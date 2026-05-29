package com.example.mthub.quote.service;

import com.example.mthub.chatroom.entity.Chatroom;
import com.example.mthub.chatroom.repository.ChatroomRepository;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.post.entity.Post;
import com.example.mthub.post.entity.PostStatus;
import com.example.mthub.post.repository.PostRepository;
import com.example.mthub.quote.dto.QuoteCreateRequest;
import com.example.mthub.quote.dto.QuoteResponse;
import com.example.mthub.quote.dto.QuoteUpdateRequest;
import com.example.mthub.quote.entity.Quote;
import com.example.mthub.quote.entity.QuoteStatus;
import com.example.mthub.quote.repository.QuoteRepository;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class QuoteService {

    private final QuoteRepository quoteRepository;
    private final PostRepository postRepository;
    private final UserRepository userRepository;
    private final ChatroomRepository chatroomRepository;
    private final NotificationService notificationService;

    @Transactional
    public QuoteResponse createQuote(Long hostId, Long postId, QuoteCreateRequest request) {
        User host = userRepository.findById(hostId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));

        if (post.getStatus() == PostStatus.CLOSED) {
            throw new CustomException(ErrorCode.POST_ALREADY_CLOSED);
        }
        if (quoteRepository.existsByPost_PostIdAndHost_UserId(postId, hostId)) {
            throw new CustomException(ErrorCode.QUOTE_ALREADY_EXISTS);
        }

        Quote quote = Quote.builder()
                .post(post)
                .host(host)
                .price(request.getPrice())
                .description(request.getDescription())
                .status(QuoteStatus.PENDING)
                .build();

        return new QuoteResponse(quoteRepository.save(quote));
    }

    public List<QuoteResponse> getQuotesByPost(Long postId) {
        return quoteRepository.findByPost_PostId(postId).stream()
                .map(QuoteResponse::new)
                .toList();
    }

    public List<QuoteResponse> getMyQuotes(Long hostId) {
        return quoteRepository.findByHost_UserId(hostId).stream()
                .map(QuoteResponse::new)
                .toList();
    }

    @Transactional
    public QuoteResponse acceptQuote(Long userId, Long quoteId) {
        Quote quote = quoteRepository.findById(quoteId)
                .orElseThrow(() -> new CustomException(ErrorCode.QUOTE_NOT_FOUND));

        if (!quote.getPost().getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.POST_NOT_OWNER);
        }
        if (quote.getStatus() != QuoteStatus.PENDING) {
            throw new CustomException(ErrorCode.QUOTE_NOT_PENDING);
        }

        quote.accept();

        Post post = quote.getPost();
        post.close();

        Chatroom chatroom = Chatroom.builder()
                .post(post)
                .quote(quote)
                .guest(post.getUser())
                .host(quote.getHost())
                .build();
        chatroomRepository.save(chatroom);

        notificationService.send(quote.getHost(), NotificationType.QUOTE_ACCEPTED,
                "'" + post.getTitle() + "' 게시글에 제출한 견적이 수락되었습니다.");

        return new QuoteResponse(quote);
    }

    @Transactional
    public QuoteResponse rejectQuote(Long userId, Long quoteId) {
        Quote quote = quoteRepository.findById(quoteId)
                .orElseThrow(() -> new CustomException(ErrorCode.QUOTE_NOT_FOUND));

        if (!quote.getPost().getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.POST_NOT_OWNER);
        }
        if (quote.getStatus() != QuoteStatus.PENDING) {
            throw new CustomException(ErrorCode.QUOTE_NOT_PENDING);
        }

        quote.reject();

        notificationService.send(quote.getHost(), NotificationType.QUOTE_REJECTED,
                "'" + quote.getPost().getTitle() + "' 게시글에 제출한 견적이 거절되었습니다.");

        return new QuoteResponse(quote);
    }

    @Transactional
    public QuoteResponse updateQuote(Long hostId, Long quoteId, QuoteUpdateRequest request) {
        Quote quote = quoteRepository.findById(quoteId)
                .orElseThrow(() -> new CustomException(ErrorCode.QUOTE_NOT_FOUND));

        if (!quote.getHost().getUserId().equals(hostId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        if (quote.getStatus() != QuoteStatus.PENDING) {
            throw new CustomException(ErrorCode.QUOTE_NOT_PENDING);
        }

        quote.update(request.getPrice(), request.getDescription());
        return new QuoteResponse(quote);
    }
}
