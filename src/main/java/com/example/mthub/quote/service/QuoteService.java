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
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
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
    private final ReservationRepository reservationRepository;

    @Transactional
    public QuoteResponse createQuote(Long hostId, Long postId, QuoteCreateRequest request) {
        User host = userRepository.findById(hostId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));

        if (!post.isRecruiting()) {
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
        Quote saved = quoteRepository.save(quote);

        // ✅ 견적 제출과 동시에 채팅방 생성 — 채팅으로 조건을 조율한 뒤 견적을 수락하는 구조
        Chatroom chatroom = Chatroom.builder()
                .post(post)
                .quote(saved)
                .guest(post.getUser())
                .host(host)
                .build();
        chatroomRepository.save(chatroom);

        notificationService.send(post.getUser(), NotificationType.QUOTE_RECEIVED,
                host.getName() + "님이 '" + post.getTitle() + "' 게시글에 견적을 보냈습니다. 채팅으로 조건을 조율해보세요.",
                NotificationTarget.POST, post.getPostId());

        return new QuoteResponse(saved);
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

        // 요청 하나에는 견적 하나만 수락된다 — 이미 마감(다른 견적 수락·작성자 마감)된 글이면 막는다 (통합테스트 I-01)
        // 글 행을 잠가서, 두 견적을 동시에 수락해도 뒤에 온 요청은 마감된 글을 보게 한다
        Post post = postRepository.findByIdForUpdate(quote.getPost().getPostId())
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));
        if (post.getStatus() != PostStatus.RECRUITING) {
            throw new CustomException(ErrorCode.POST_ALREADY_CLOSED);
        }

        quote.accept();
        post.close();

        // ✅ 채팅방은 견적 제출 시 이미 생성됨 — 여기서는 상태 변경만 처리

        // ✅ 견적 수락 = 게스트·호스트 합의 완료 — 결제만 남은 CONFIRMED 예약 생성
        Reservation reservation = Reservation.builder()
                .guest(post.getUser())
                .quote(quote)
                .startDate(post.getStartDate())
                .endDate(post.getEndDate())
                .headcount(post.getHeadcount())
                .reservationStatus(ReservationStatus.CONFIRMED)
                .paymentStatus(PaymentStatus.PENDING)
                .build();
        reservationRepository.save(reservation);

        notificationService.send(quote.getHost(), NotificationType.QUOTE_ACCEPTED,
                "'" + post.getTitle() + "' 게시글에 제출한 견적이 수락되었습니다.",
                NotificationTarget.POST, post.getPostId());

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
                "'" + quote.getPost().getTitle() + "' 게시글에 제출한 견적이 거절되었습니다.",
                NotificationTarget.POST, quote.getPost().getPostId());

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
