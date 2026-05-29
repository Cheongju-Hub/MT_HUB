package com.example.mthub.post.repository;

import com.example.mthub.post.entity.Post;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface PostRepository extends JpaRepository<Post, Long> {

    List<Post> findByUser_UserId(Long userId);
}
