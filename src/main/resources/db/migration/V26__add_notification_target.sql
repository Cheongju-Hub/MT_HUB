-- 알림을 눌렀을 때 이동할 대상 (없으면 NULL — 기존 알림과 이동할 화면이 없는 알림)
ALTER TABLE notifications ADD COLUMN target_type VARCHAR(20);
ALTER TABLE notifications ADD COLUMN target_id BIGINT;
ALTER TABLE notifications ADD CONSTRAINT ck_notifications_target_type
    CHECK (target_type IS NULL OR target_type IN ('POST', 'RESERVATION', 'CHAT_ROOM', 'SERVICE'));
