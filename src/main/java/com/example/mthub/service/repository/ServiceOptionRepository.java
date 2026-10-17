package com.example.mthub.service.repository;

import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.service.entity.ServiceOption;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface ServiceOptionRepository extends JpaRepository<ServiceOption, Long> {

    // 카테고리별 옵션 가격 집계: [최저, 평균, 최고, 옵션 수] 한 행 (옵션이 없으면 count 0, 나머지 null)
    @Query("SELECT MIN(o.price), AVG(o.price), MAX(o.price), COUNT(o) FROM ServiceOption o WHERE o.hostService.category = :category")
    List<Object[]> aggregatePriceByCategory(@Param("category") PostCategory category);
}
