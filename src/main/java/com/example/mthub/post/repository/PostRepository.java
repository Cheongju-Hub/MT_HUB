package com.example.mthub.post.repository;

import com.example.mthub.post.entity.Post;
import com.example.mthub.post.entity.PostStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface PostRepository extends JpaRepository<Post, Long> {

    List<Post> findByUser_UserId(Long userId);

    /**
     * 모집 중인 글만 마감한다 — 바뀐 행 수(1이면 이번 요청이 마감, 0이면 이미 마감된 글).
     * DB가 한 문장으로 확인과 변경을 함께 하므로, 같은 글의 견적 두 개를 동시에 수락해도 하나만 1을 받는다.
     * (먼저 읽어 둔 엔티티의 상태는 다른 트랜잭션의 변경을 못 볼 수 있어 조건부 UPDATE로 한다)
     */
    @Modifying(flushAutomatically = true)
    @Query("UPDATE Post p SET p.status = :closed WHERE p.postId = :postId AND p.status = :recruiting")
    int closeIfRecruiting(@Param("postId") Long postId,
                          @Param("recruiting") PostStatus recruiting,
                          @Param("closed") PostStatus closed);
}
