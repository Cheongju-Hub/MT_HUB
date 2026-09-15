package com.example.mthub.wish.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.post.entity.Post;
import com.example.mthub.post.repository.PostRepository;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import com.example.mthub.wish.dto.WishResponse;
import com.example.mthub.wish.entity.Wish;
import com.example.mthub.wish.repository.WishRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class WishService {

    private final WishRepository wishRepository;
    private final UserRepository userRepository;
    private final HostServiceRepository hostServiceRepository;
    private final PostRepository postRepository;

    @Transactional
    public WishResponse addWish(Long userId, Long serviceId) {
        if (wishRepository.existsByUser_UserIdAndService_ServiceId(userId, serviceId)) {
            throw new CustomException(ErrorCode.DUPLICATE);
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));

        Wish wish = Wish.builder().user(user).service(service).build();
        return new WishResponse(wishRepository.save(wish));
    }

    @Transactional
    public void removeWish(Long userId, Long serviceId) {
        Wish wish = wishRepository.findByUser_UserIdAndService_ServiceId(userId, serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.NOT_FOUND));
        wishRepository.delete(wish);
    }

    public List<WishResponse> getMyWishes(Long userId) {
        return wishRepository.findByUser_UserId(userId).stream()
                .map(WishResponse::new)
                .toList();
    }

    @Transactional
    public WishResponse addPostWish(Long userId, Long postId) {
        if (wishRepository.existsByUser_UserIdAndPost_PostId(userId, postId)) {
            throw new CustomException(ErrorCode.DUPLICATE);
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));

        Wish wish = Wish.builder().user(user).post(post).build();
        return new WishResponse(wishRepository.save(wish));
    }

    @Transactional
    public void removePostWish(Long userId, Long postId) {
        Wish wish = wishRepository.findByUser_UserIdAndPost_PostId(userId, postId)
                .orElseThrow(() -> new CustomException(ErrorCode.NOT_FOUND));
        wishRepository.delete(wish);
    }
}
