package com.example.mthub.stats.service;

import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.service.repository.ServiceOptionRepository;
import com.example.mthub.stats.dto.PriceStatsResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class StatsService {

    private final ServiceOptionRepository serviceOptionRepository;

    public PriceStatsResponse priceStats(PostCategory category) {
        List<Object[]> rows = serviceOptionRepository.aggregatePriceByCategory(category);
        Object[] row = rows.isEmpty() ? new Object[]{null, null, null, 0L} : rows.get(0);

        long count = ((Number) row[3]).longValue();
        return new PriceStatsResponse(
                toInt(row[0]),
                row[1] == null ? null : (int) Math.round(((Number) row[1]).doubleValue()),
                toInt(row[2]),
                category.getPriceBasis().getStatsLabel(),
                count);
    }

    private static Integer toInt(Object value) {
        return value == null ? null : ((Number) value).intValue();
    }
}
