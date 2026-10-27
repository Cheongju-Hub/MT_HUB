package com.example.mthub.post.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.keyword.service.KeywordAlertService;
import com.example.mthub.post.dto.PostCreateRequest;
import com.example.mthub.post.dto.PostResponse;
import com.example.mthub.post.dto.PostUpdateRequest;
import com.example.mthub.post.entity.Post;
import com.example.mthub.post.entity.PostStatus;
import com.example.mthub.post.repository.PostRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class PostService {

    private final PostRepository postRepository;
    private final UserRepository userRepository;
    private final KeywordAlertService keywordAlertService;

    @Transactional
    public PostResponse createPost(Long userId, PostCreateRequest request) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        Post post = Post.builder()
                .user(user)
                .title(request.getTitle())
                .content(request.getContent())
                .region(request.getRegion())
                .startDate(request.getStartDate())
                .endDate(request.getEndDate())
                .headcount(request.getHeadcount())
                .budget(request.getBudget())
                .category(request.getCategory())
                .status(PostStatus.RECRUITING)
                .build();

        Post saved = postRepository.save(post);
        // 키워드 알림을 등록한 사용자에게 새 요청글을 알린다
        keywordAlertService.notifyNewPost(saved);
        return new PostResponse(saved);
    }

    public List<PostResponse> getPosts() {
        return postRepository.findAll().stream()
                .map(PostResponse::new)
                .toList();
    }

    public PostResponse getPost(Long postId) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));
        return new PostResponse(post);
    }

    @Transactional
    public PostResponse updatePost(Long userId, Long postId, PostUpdateRequest request) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));

        if (!post.getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.POST_NOT_OWNER);
        }
        if (!post.isRecruiting()) {
            throw new CustomException(ErrorCode.POST_ALREADY_CLOSED);
        }

        post.update(request.getTitle(), request.getContent(), request.getRegion(),
                request.getStartDate(), request.getEndDate(),
                request.getHeadcount(), request.getBudget(), request.getCategory());
        return new PostResponse(post);
    }

    @Transactional
    public PostResponse closePost(Long userId, Long postId) {
        Post post = postRepository.findById(postId)
                .orElseThrow(() -> new CustomException(ErrorCode.POST_NOT_FOUND));

        if (!post.getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.POST_NOT_OWNER);
        }
        if (!post.isRecruiting()) {
            throw new CustomException(ErrorCode.POST_ALREADY_CLOSED);
        }

        post.close();
        return new PostResponse(post);
    }

    public List<PostResponse> getMyPosts(Long userId) {
        return postRepository.findByUser_UserId(userId).stream()
                .map(PostResponse::new)
                .toList();
    }
}
