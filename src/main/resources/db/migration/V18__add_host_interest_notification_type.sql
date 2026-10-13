-- 추천 매칭에서 게스트가 호스트에게 관심을 보낼 때 쓰는 알림 타입(HOST_INTEREST_RECEIVED)을 허용
ALTER TABLE notifications DROP CONSTRAINT ck_notifications_type;
ALTER TABLE notifications ADD CONSTRAINT ck_notifications_type
    CHECK (type IN ('QUOTE_RECEIVED', 'QUOTE_ACCEPTED', 'QUOTE_REJECTED', 'MESSAGE_RECEIVED',
                    'RESERVATION_CONFIRMED', 'RESERVATION_CANCELLED', 'HOST_INTEREST_RECEIVED'));
