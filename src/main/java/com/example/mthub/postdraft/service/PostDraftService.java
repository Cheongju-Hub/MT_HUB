package com.example.mthub.postdraft.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.postdraft.dto.PostDraftRequest;
import com.example.mthub.postdraft.dto.PostDraftResponse;
import com.example.mthub.postdraft.entity.PostDraft;
import com.example.mthub.postdraft.repository.PostDraftRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class PostDraftService {

    private final PostDraftRepository postDraftRepository;
    private final UserRepository userRepository;

    public PostDraftResponse getDraft(Long userId) {
        return postDraftRepository.findByUser_UserId(userId)
                .map(PostDraftResponse::new)
                .orElse(null);
    }

    @Transactional
    public PostDraftResponse saveDraft(Long userId, PostDraftRequest request) {
        PostDraft draft = postDraftRepository.findByUser_UserId(userId).orElseGet(() -> {
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
            return postDraftRepository.save(PostDraft.builder().user(user).build());
        });
        draft.update(request.getTitle(), request.getContent(), request.getRegion(),
                request.getStartDate(), request.getEndDate(),
                request.getHeadcount(), request.getBudget(), request.getCategory());
        return new PostDraftResponse(draft);
    }

    @Transactional
    public void deleteDraft(Long userId) {
        postDraftRepository.findByUser_UserId(userId).ifPresent(postDraftRepository::delete);
    }
}
