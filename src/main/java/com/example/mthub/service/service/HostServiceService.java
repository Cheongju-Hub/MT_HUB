package com.example.mthub.service.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.common.file.FileStorageService;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.dto.ServiceCreateRequest;
import com.example.mthub.service.dto.ServiceOptionCreateRequest;
import com.example.mthub.service.dto.ServiceOptionResponse;
import com.example.mthub.service.dto.ServiceResponse;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.service.repository.ServiceOptionRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class HostServiceService {

    private final HostServiceRepository hostServiceRepository;
    private final ServiceOptionRepository serviceOptionRepository;
    private final UserRepository userRepository;
    private final ReviewRepository reviewRepository;
    private final ReservationRepository reservationRepository;
    private final FileStorageService fileStorageService;

    @Transactional
    public ServiceResponse createService(Long hostId, ServiceCreateRequest request) {
        User host = userRepository.findById(hostId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        HostService service = HostService.builder()
                .host(host)
                .title(request.getTitle())
                .description(request.getDescription())
                .region(request.getRegion())
                .category(request.getCategory())
                .build();

        HostService saved = hostServiceRepository.save(service);
        return new ServiceResponse(saved, null);
    }

    public List<ServiceResponse> getServices() {
        return hostServiceRepository.findAll().stream()
                .map(s -> new ServiceResponse(s, reviewRepository.findAverageRatingByHostId(s.getHost().getUserId())))
                .toList();
    }

    public List<ServiceResponse> getMyServices(Long userId) {
        return hostServiceRepository.findByHost_UserId(userId).stream()
                .map(s -> new ServiceResponse(s, reviewRepository.findAverageRatingByHostId(userId)))
                .toList();
    }

    public ServiceResponse getService(Long serviceId) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        Double avg = reviewRepository.findAverageRatingByHostId(service.getHost().getUserId());
        return new ServiceResponse(service, avg);
    }

    @Transactional
    public ServiceResponse updateService(Long userId, Long serviceId, ServiceCreateRequest request) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        service.update(request.getTitle(), request.getDescription(), request.getRegion(), request.getCategory());
        Double avg = reviewRepository.findAverageRatingByHostId(userId);
        return new ServiceResponse(service, avg);
    }

    @Transactional
    public void deleteService(Long userId, Long serviceId) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        if (reservationRepository.existsByServiceOption_HostService_ServiceId(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_HAS_RESERVATION);
        }
        hostServiceRepository.delete(service);
    }

    @Transactional
    public ServiceOptionResponse addOption(Long userId, Long serviceId, ServiceOptionCreateRequest request) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }

        ServiceOption option = ServiceOption.builder()
                .hostService(service)
                .name(request.getName())
                .description(request.getDescription())
                .price(request.getPrice())
                .capacity(request.getCapacity())
                .build();

        return new ServiceOptionResponse(serviceOptionRepository.save(option));
    }

    @Transactional
    public void deleteOption(Long userId, Long serviceId, Long optionId) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        ServiceOption option = serviceOptionRepository.findById(optionId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND));
        if (!option.getHostService().getServiceId().equals(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND);
        }
        serviceOptionRepository.delete(option);
    }

    @Transactional
    public ServiceResponse uploadServiceImage(Long userId, Long serviceId, MultipartFile file) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        service.updateImage(fileStorageService.store(file));
        Double avg = reviewRepository.findAverageRatingByHostId(userId);
        return new ServiceResponse(service, avg);
    }

    @Transactional
    public ServiceOptionResponse uploadOptionImage(Long userId, Long serviceId, Long optionId, MultipartFile file) {
        HostService service = hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        ServiceOption option = serviceOptionRepository.findById(optionId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND));
        if (!option.getHostService().getServiceId().equals(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND);
        }
        option.updateImage(fileStorageService.store(file));
        return new ServiceOptionResponse(option);
    }
}
