package com.example.mthub.service.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.common.file.FileStorageService;
import com.example.mthub.matching.service.DateAvailability;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.dto.ImageResponse;
import com.example.mthub.service.dto.ServiceCreateRequest;
import com.example.mthub.service.dto.ServiceOptionCreateRequest;
import com.example.mthub.service.dto.ServiceOptionDetailResponse;
import com.example.mthub.service.dto.ServiceOptionDetailResponse.BookedPeriod;
import com.example.mthub.service.dto.ServiceOptionDetailResponse.OtherOption;
import com.example.mthub.service.dto.ServiceOptionDetailResponse.ServiceSummary;
import com.example.mthub.service.dto.ServiceOptionResponse;
import com.example.mthub.service.dto.ServiceResponse;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.OptionImage;
import com.example.mthub.service.entity.ServiceImage;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.service.repository.ServiceOptionRepository;
import com.example.mthub.post.entity.PriceBasis;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.multipart.MultipartFile;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class HostServiceService {

    /** 서비스 하나, 옵션 하나에 등록할 수 있는 사진 수 */
    static final int MAX_IMAGES = 10;
    // 예약된 날짜를 앞으로 얼마나 보여줄지
    private static final int BOOKED_LOOKAHEAD_DAYS = 365;

    private final HostServiceRepository hostServiceRepository;
    private final ServiceOptionRepository serviceOptionRepository;
    private final UserRepository userRepository;
    private final ReviewRepository reviewRepository;
    private final ReservationRepository reservationRepository;
    private final FileStorageService fileStorageService;

    // ---------- 서비스 ----------

    @Transactional
    public ServiceResponse createService(Long hostId, ServiceCreateRequest request) {
        return createService(hostId, request, List.of());
    }

    /** 서비스를 등록하면서 사진도 여러 장 함께 올린다 (사진은 없어도 된다) */
    @Transactional
    public ServiceResponse createService(Long hostId, ServiceCreateRequest request, List<MultipartFile> images) {
        User host = userRepository.findById(hostId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        // 사진 형식과 장수는 서비스를 저장하기 전에 먼저 확인한다
        List<String> urls = storeImages(images, 0, false);

        HostService service = HostService.builder()
                .host(host)
                .title(request.getTitle())
                .description(request.getDescription())
                .region(request.getRegion())
                .category(request.getCategory())
                .build();
        urls.forEach(service::addImage);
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
        HostService service = findService(serviceId);
        Double avg = reviewRepository.findAverageRatingByHostId(service.getHost().getUserId());
        return new ServiceResponse(service, avg);
    }

    @Transactional
    public ServiceResponse updateService(Long userId, Long serviceId, ServiceCreateRequest request) {
        HostService service = findOwnedService(userId, serviceId);
        service.update(request.getTitle(), request.getDescription(), request.getRegion(), request.getCategory());
        Double avg = reviewRepository.findAverageRatingByHostId(userId);
        return new ServiceResponse(service, avg);
    }

    @Transactional
    public void deleteService(Long userId, Long serviceId) {
        HostService service = findOwnedService(userId, serviceId);
        if (reservationRepository.existsByServiceOption_HostService_ServiceId(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_HAS_RESERVATION);
        }
        // 서비스와 옵션의 사진 파일도 함께 지운다 (삭제가 커밋된 뒤에)
        List<String> urls = new ArrayList<>(service.getImages().stream().map(ServiceImage::getUrl).toList());
        service.getOptions().forEach(o -> o.getImages().forEach(i -> urls.add(i.getUrl())));
        hostServiceRepository.delete(service);
        deleteFilesAfterCommit(urls);
    }

    // ---------- 옵션 ----------

    @Transactional
    public ServiceOptionResponse addOption(Long userId, Long serviceId, ServiceOptionCreateRequest request) {
        return addOption(userId, serviceId, request, List.of());
    }

    /** 옵션을 등록하면서 사진도 여러 장 함께 올린다 (사진은 없어도 된다) */
    @Transactional
    public ServiceOptionResponse addOption(Long userId, Long serviceId, ServiceOptionCreateRequest request,
                                           List<MultipartFile> images) {
        HostService service = findOwnedService(userId, serviceId);
        List<String> urls = storeImages(images, 0, false);

        checkBaseCapacity(request);
        ServiceOption option = ServiceOption.builder()
                .hostService(service)
                .name(request.getName())
                .description(request.getDescription())
                .price(request.getPrice())
                .capacity(request.getCapacity())
                .baseCapacity(request.getBaseCapacity())
                .amenities(new ArrayList<>(normalizeAmenities(request.getAmenities())))
                .build();
        urls.forEach(option::addImage);
        return new ServiceOptionResponse(serviceOptionRepository.save(option));
    }

    /**
     * 옵션 정보를 고친다 (이름, 설명, 가격, 최대 인원, 기준 인원, 편의시설을 모두 새 값으로 바꾼다. 사진은 건드리지 않는다).
     * 아직 끝나지 않은 예약이 있는 옵션은 예약 금액이 바뀌지 않도록 가격을 바꿀 수 없고,
     * 이미 예약된 인원보다 최대 인원을 작게 줄일 수도 없다.
     */
    @Transactional
    public ServiceOptionResponse updateOption(Long userId, Long serviceId, Long optionId, ServiceOptionCreateRequest request) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        checkBaseCapacity(request);

        List<Reservation> upcoming = reservationRepository.findUpcomingByOption(
                optionId, List.of(ReservationStatus.PENDING, ReservationStatus.CONFIRMED), LocalDate.now());
        if (!upcoming.isEmpty()) {
            if (!option.getPrice().equals(request.getPrice())) {
                throw new CustomException(ErrorCode.OPTION_PRICE_LOCKED);
            }
            int maxHeadcount = upcoming.stream()
                    .mapToInt(r -> r.getHeadcount() == null ? 0 : r.getHeadcount()).max().orElse(0);
            if (request.getCapacity() < maxHeadcount) {
                throw new CustomException(ErrorCode.OPTION_CAPACITY_TOO_SMALL);
            }
        }

        option.update(request.getName(), request.getDescription(), request.getPrice(), request.getCapacity(),
                request.getBaseCapacity(), normalizeAmenities(request.getAmenities()));
        return new ServiceOptionResponse(option);
    }

    private void checkBaseCapacity(ServiceOptionCreateRequest request) {
        if (request.getBaseCapacity() != null && request.getBaseCapacity() > request.getCapacity()) {
            throw new CustomException(ErrorCode.OPTION_BASE_CAPACITY_INVALID);
        }
    }

    // 앞뒤 공백을 지우고, 빈 값과 중복(대소문자 무시)을 빼고, 입력한 순서를 유지한다
    private List<String> normalizeAmenities(List<String> amenities) {
        if (amenities == null) return List.of();
        java.util.LinkedHashMap<String, String> unique = new java.util.LinkedHashMap<>();
        for (String amenity : amenities) {
            if (amenity == null) continue;
            String trimmed = amenity.trim().replaceAll("\s+", " ");
            if (!trimmed.isEmpty()) {
                unique.putIfAbsent(trimmed.toLowerCase(java.util.Locale.ROOT), trimmed);
            }
        }
        return new ArrayList<>(unique.values());
    }

    @Transactional
    public void deleteOption(Long userId, Long serviceId, Long optionId) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        List<String> urls = option.getImages().stream().map(OptionImage::getUrl).toList();
        serviceOptionRepository.delete(option);
        deleteFilesAfterCommit(urls);
    }

    /** 옵션 상세 페이지 — 옵션 정보, 서비스 요약, 이미 예약된 기간, 같은 서비스의 다른 옵션 */
    public ServiceOptionDetailResponse getOptionDetail(Long serviceId, Long optionId) {
        HostService service = findService(serviceId);
        ServiceOption option = findOption(serviceId, optionId);

        PriceBasis basis = service.getCategory() == null ? null : service.getCategory().getPriceBasis();
        Long hostId = service.getHost().getUserId();
        Double avg = reviewRepository.findAverageRatingByHostId(hostId);
        ServiceSummary summary = new ServiceSummary(
                service.getServiceId(), service.getTitle(), service.getDescription(), service.getRegion(),
                service.getCategory(), service.getCategory() == null ? null : service.getCategory().getLabel(),
                service.getImageUrl(), service.getImages().stream().map(ImageResponse::of).toList(),
                hostId, service.getHost().getName(),
                avg == null ? null : Math.round(avg * 10.0) / 10.0,
                reviewRepository.countByHost_UserId(hostId));

        List<OtherOption> others = service.getOptions().stream()
                .filter(o -> !o.getOptionId().equals(optionId))
                .map(o -> new OtherOption(o.getOptionId(), o.getName(), o.getPrice(), o.getCapacity(), o.getImageUrl()))
                .toList();

        return new ServiceOptionDetailResponse(
                option.getOptionId(), option.getName(), option.getDescription(), option.getPrice(),
                basis == null ? null : basis.getUnit(), option.getCapacity(),
                option.getBaseCapacity(), List.copyOf(option.getAmenities()),
                option.getImageUrl(), option.getImages().stream().map(ImageResponse::of).toList(),
                summary, bookedPeriods(option, basis), others);
    }

    // 앞으로 1년 안에 이 옵션이 이미 예약된 기간 (대기/확정 예약) — 예약이 겹치지 않는 날짜를 고르는 데 쓴다
    private List<BookedPeriod> bookedPeriods(ServiceOption option, PriceBasis basis) {
        LocalDate today = LocalDate.now();
        List<Reservation> reservations = reservationRepository.findActiveOverlapping(
                List.of(option.getOptionId()),
                List.of(ReservationStatus.PENDING, ReservationStatus.CONFIRMED),
                today, today.plusDays(BOOKED_LOOKAHEAD_DAYS));
        return reservations.stream()
                .map(r -> new BookedPeriod(r.getStartDate(),
                        DateAvailability.lastOccupiedDay(basis, r.getStartDate(), r.getEndDate())))
                .sorted(Comparator.comparing(BookedPeriod::startDate))
                .toList();
    }

    // ---------- 서비스 사진 ----------

    /** 사진을 여러 장 한 번에 추가한다 (기존 사진 뒤에 붙는다) */
    @Transactional
    public ServiceResponse addServiceImages(Long userId, Long serviceId, List<MultipartFile> files) {
        HostService service = findOwnedService(userId, serviceId);
        List<String> urls = storeImages(files, service.getImages().size(), true);
        urls.forEach(service::addImage);
        hostServiceRepository.flush(); // 새 사진의 번호(imageId)가 응답에 들어가도록 먼저 저장한다
        return serviceResponse(service, userId);
    }

    @Transactional
    public ServiceResponse deleteServiceImage(Long userId, Long serviceId, Long imageId) {
        HostService service = findOwnedService(userId, serviceId);
        ServiceImage image = service.findImage(imageId);
        if (image == null) {
            throw new CustomException(ErrorCode.IMAGE_NOT_FOUND);
        }
        String url = image.getUrl();
        service.removeImage(image);
        deleteFilesAfterCommit(List.of(url));
        return serviceResponse(service, userId);
    }

    /** 사진 순서를 바꾼다. 맨 앞 사진이 대표 사진이 된다 */
    @Transactional
    public ServiceResponse reorderServiceImages(Long userId, Long serviceId, List<Long> imageIds) {
        HostService service = findOwnedService(userId, serviceId);
        if (!service.reorderImages(imageIds)) {
            throw new CustomException(ErrorCode.IMAGE_ORDER_INVALID);
        }
        return serviceResponse(service, userId);
    }

    /** (기존 API) 사진 한 장으로 대표 사진을 바꾼다 — 대표 사진 자리만 교체하고 나머지 사진은 그대로 둔다 */
    @Transactional
    public ServiceResponse uploadServiceImage(Long userId, Long serviceId, MultipartFile file) {
        HostService service = findOwnedService(userId, serviceId);
        String url = storeImages(List.of(file), 0, true).get(0);
        String previous = service.replaceCoverImage(url);
        hostServiceRepository.flush();
        if (previous != null) {
            deleteFilesAfterCommit(List.of(previous));
        }
        return serviceResponse(service, userId);
    }

    // ---------- 옵션 사진 ----------

    @Transactional
    public ServiceOptionResponse addOptionImages(Long userId, Long serviceId, Long optionId, List<MultipartFile> files) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        List<String> urls = storeImages(files, option.getImages().size(), true);
        urls.forEach(option::addImage);
        serviceOptionRepository.flush(); // 새 사진의 번호(imageId)가 응답에 들어가도록 먼저 저장한다
        return new ServiceOptionResponse(option);
    }

    @Transactional
    public ServiceOptionResponse deleteOptionImage(Long userId, Long serviceId, Long optionId, Long imageId) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        OptionImage image = option.findImage(imageId);
        if (image == null) {
            throw new CustomException(ErrorCode.IMAGE_NOT_FOUND);
        }
        String url = image.getUrl();
        option.removeImage(image);
        deleteFilesAfterCommit(List.of(url));
        return new ServiceOptionResponse(option);
    }

    @Transactional
    public ServiceOptionResponse reorderOptionImages(Long userId, Long serviceId, Long optionId, List<Long> imageIds) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        if (!option.reorderImages(imageIds)) {
            throw new CustomException(ErrorCode.IMAGE_ORDER_INVALID);
        }
        return new ServiceOptionResponse(option);
    }

    /** (기존 API) 사진 한 장으로 대표 사진을 바꾼다 — 대표 사진 자리만 교체하고 나머지 사진은 그대로 둔다 */
    @Transactional
    public ServiceOptionResponse uploadOptionImage(Long userId, Long serviceId, Long optionId, MultipartFile file) {
        findOwnedService(userId, serviceId);
        ServiceOption option = findOption(serviceId, optionId);
        String url = storeImages(List.of(file), 0, true).get(0);
        String previous = option.replaceCoverImage(url);
        serviceOptionRepository.flush();
        if (previous != null) {
            deleteFilesAfterCommit(List.of(previous));
        }
        return new ServiceOptionResponse(option);
    }

    // ---------- 공통 ----------

    private HostService findService(Long serviceId) {
        return hostServiceRepository.findById(serviceId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_NOT_FOUND));
    }

    private HostService findOwnedService(Long userId, Long serviceId) {
        HostService service = findService(serviceId);
        if (!service.getHost().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        return service;
    }

    private ServiceOption findOption(Long serviceId, Long optionId) {
        ServiceOption option = serviceOptionRepository.findById(optionId)
                .orElseThrow(() -> new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND));
        if (!option.getHostService().getServiceId().equals(serviceId)) {
            throw new CustomException(ErrorCode.SERVICE_OPTION_NOT_FOUND);
        }
        return option;
    }

    private ServiceResponse serviceResponse(HostService service, Long hostId) {
        return new ServiceResponse(service, reviewRepository.findAverageRatingByHostId(hostId));
    }

    /**
     * 사진을 저장하고 주소를 돌려준다.
     * - 형식과 장수를 먼저 전부 확인한 뒤 저장해서, 일부만 저장되는 일이 없다
     * - 저장하다 실패하면 이미 저장한 파일을 지우고, 이후 DB 저장이 롤백돼도 저장된 파일을 지운다
     *
     * @param alreadyHave 이미 등록된 사진 수 (최대 장수 확인용)
     * @param required    true 면 사진이 하나도 없을 때 오류 (사진 추가 API), false 면 없어도 됨 (등록 API)
     */
    private List<String> storeImages(List<MultipartFile> files, int alreadyHave, boolean required) {
        List<MultipartFile> given = files == null ? List.of()
                : files.stream().filter(f -> f != null && !f.isEmpty()).toList();
        if (given.isEmpty()) {
            if (required) {
                throw new CustomException(ErrorCode.IMAGE_REQUIRED);
            }
            return List.of();
        }
        if (alreadyHave + given.size() > MAX_IMAGES) {
            throw new CustomException(ErrorCode.IMAGE_LIMIT_EXCEEDED);
        }
        given.forEach(fileStorageService::validate);

        List<String> stored = new ArrayList<>();
        try {
            for (MultipartFile file : given) {
                stored.add(fileStorageService.store(file));
            }
        } catch (RuntimeException e) {
            stored.forEach(fileStorageService::delete);
            throw e;
        }
        deleteFilesIfRolledBack(stored);
        return stored;
    }

    // 지금 트랜잭션이 커밋된 뒤에 파일을 지운다 (커밋되지 않았다면 지우지 않는다)
    private void deleteFilesAfterCommit(List<String> urls) {
        if (urls.isEmpty()) return;
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    urls.forEach(fileStorageService::delete);
                }
            });
        } else {
            urls.forEach(fileStorageService::delete);
        }
    }

    // 지금 트랜잭션이 롤백되면 방금 저장한 파일을 지운다 (DB 에는 없는데 파일만 남는 것을 막는다)
    private void deleteFilesIfRolledBack(List<String> urls) {
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCompletion(int status) {
                    if (status != STATUS_COMMITTED) {
                        urls.forEach(fileStorageService::delete);
                    }
                }
            });
        }
    }
}
