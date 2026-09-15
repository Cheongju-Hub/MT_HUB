package com.example.mthub.postdraft.repository;

import com.example.mthub.postdraft.entity.PostDraft;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface PostDraftRepository extends JpaRepository<PostDraft, Long> {
    Optional<PostDraft> findByUser_UserId(Long userId);
}
