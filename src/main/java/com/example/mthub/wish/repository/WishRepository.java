package com.example.mthub.wish.repository;

import com.example.mthub.wish.entity.Wish;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface WishRepository extends JpaRepository<Wish, Long> {
    List<Wish> findByUser_UserId(Long userId);
    Optional<Wish> findByUser_UserIdAndService_ServiceId(Long userId, Long serviceId);
    boolean existsByUser_UserIdAndService_ServiceId(Long userId, Long serviceId);
    Optional<Wish> findByUser_UserIdAndPost_PostId(Long userId, Long postId);
    boolean existsByUser_UserIdAndPost_PostId(Long userId, Long postId);
}
