package com.example.mthub.service.repository;

import com.example.mthub.service.entity.HostService;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface HostServiceRepository extends JpaRepository<HostService, Long> {
    List<HostService> findByHost_UserId(Long userId);
}
