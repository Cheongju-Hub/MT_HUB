package com.example.mthub.chatroom.repository;

import com.example.mthub.chatroom.entity.Chatroom;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface ChatroomRepository extends JpaRepository<Chatroom, Long> {
    List<Chatroom> findByGuest_UserIdOrHost_UserId(Long guestId, Long hostId);

    // 채팅방의 참여자(게스트 또는 호스트)인지 — 실시간 구독 권한 확인용
    @Query("SELECT COUNT(c) > 0 FROM Chatroom c WHERE c.chatroomId = :chatroomId "
            + "AND (c.guest.userId = :userId OR c.host.userId = :userId)")
    boolean existsByIdAndParticipant(@Param("chatroomId") Long chatroomId, @Param("userId") Long userId);
}
