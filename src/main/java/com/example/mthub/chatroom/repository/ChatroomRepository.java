package com.example.mthub.chatroom.repository;

import com.example.mthub.chatroom.entity.Chatroom;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface ChatroomRepository extends JpaRepository<Chatroom, Long> {

    List<Chatroom> findByGuest_UserIdOrHost_UserId(Long guestId, Long hostId);
}
