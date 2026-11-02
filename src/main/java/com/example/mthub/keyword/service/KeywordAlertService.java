package com.example.mthub.keyword.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.keyword.dto.KeywordAlertResponse;
import com.example.mthub.keyword.entity.KeywordAlert;
import com.example.mthub.keyword.repository.KeywordAlertRepository;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.post.entity.Post;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class KeywordAlertService {

    static final int MAX_KEYWORDS_PER_USER = 10;
    static final int MIN_KEYWORD_LENGTH = 2;

    private final KeywordAlertRepository keywordAlertRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;

    public List<KeywordAlertResponse> getMyKeywords(Long userId) {
        return keywordAlertRepository.findByUser_UserIdOrderByCreatedAtDesc(userId).stream()
                .map(KeywordAlertResponse::new)
                .toList();
    }

    @Transactional
    public KeywordAlertResponse addKeyword(Long userId, String rawKeyword) {
        String keyword = tidy(rawKeyword);
        if (keyword.length() < MIN_KEYWORD_LENGTH) {
            throw new CustomException(ErrorCode.KEYWORD_ALERT_TOO_SHORT);
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        List<KeywordAlert> mine = keywordAlertRepository.findByUser_UserIdOrderByCreatedAtDesc(userId);
        String key = compareKey(keyword);
        if (mine.stream().anyMatch(k -> compareKey(k.getKeyword()).equals(key))) {
            throw new CustomException(ErrorCode.KEYWORD_ALERT_DUPLICATE);
        }
        if (mine.size() >= MAX_KEYWORDS_PER_USER) {
            throw new CustomException(ErrorCode.KEYWORD_ALERT_LIMIT);
        }

        KeywordAlert saved = keywordAlertRepository.save(KeywordAlert.builder().user(user).keyword(keyword).build());
        return new KeywordAlertResponse(saved);
    }

    @Transactional
    public void deleteKeyword(Long userId, Long alertId) {
        KeywordAlert alert = keywordAlertRepository.findById(alertId)
                .orElseThrow(() -> new CustomException(ErrorCode.NOT_FOUND));
        if (!alert.getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        keywordAlertRepository.delete(alert);
    }

    /**
     * 새 요청글이 올라오면, 제목/내용/지역/카테고리에 키워드가 들어 있는 사용자에게 알림을 보낸다.
     * 한 사용자의 키워드가 여럿 맞아도 알림은 글당 한 번만 보내고, 글을 쓴 본인에게는 보내지 않는다.
     *
     * @return 알림을 보낸 사용자 수
     */
    @Transactional
    public int notifyNewPost(Post post) {
        String haystack = compareKey(String.join(" ",
                nullToEmpty(post.getTitle()), nullToEmpty(post.getContent()), nullToEmpty(post.getRegion()),
                post.getCategory() == null ? "" : post.getCategory().getLabel()));

        Map<Long, List<String>> matchedByUser = new LinkedHashMap<>();
        Map<Long, User> users = new LinkedHashMap<>();
        for (KeywordAlert alert : keywordAlertRepository.findAllWithUser()) {
            User user = alert.getUser();
            if (user.getUserId().equals(post.getUser().getUserId())) continue;
            if (haystack.contains(compareKey(alert.getKeyword()))) {
                matchedByUser.computeIfAbsent(user.getUserId(), id -> new ArrayList<>()).add(alert.getKeyword());
                users.put(user.getUserId(), user);
            }
        }

        int sent = 0;
        for (Map.Entry<Long, List<String>> entry : matchedByUser.entrySet()) {
            String message = "'" + String.join("', '", entry.getValue()) + "' 키워드와 맞는 새 견적 요청이 올라왔어요: " + post.getTitle();
            if (notificationService.send(users.get(entry.getKey()), NotificationType.KEYWORD_POST_MATCHED, message,
                    NotificationTarget.POST, post.getPostId())) {
                sent++;
            }
        }
        return sent;
    }

    /** 앞뒤 공백을 지우고 연속 공백을 하나로 */
    static String tidy(String raw) {
        return raw == null ? "" : raw.trim().replaceAll("\\s+", " ");
    }

    /** 비교용 — 대소문자와 공백 차이("전세 버스"/"전세버스")를 무시한다 */
    static String compareKey(String text) {
        return text == null ? "" : text.toLowerCase(Locale.ROOT).replaceAll("\\s+", "");
    }

    private static String nullToEmpty(String s) {
        return s == null ? "" : s;
    }
}
