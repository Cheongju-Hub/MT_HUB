package com.example.mthub.quote.repository;

import com.example.mthub.quote.entity.Quote;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface QuoteRepository extends JpaRepository<Quote, Long> {

    List<Quote> findByPost_PostId(Long postId);

    List<Quote> findByHost_UserId(Long hostId);

    boolean existsByPost_PostIdAndHost_UserId(Long postId, Long hostId);
}
