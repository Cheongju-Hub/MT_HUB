-- 자동 테스트가 DB에 남긴 "e2e …" 데이터를 모두 지운다 (전시 전 운영 DB에서 한 번).
-- 사용: psql -U postgres -h localhost -d mt_hub -f frontend/test/cleanup_e2e.sql
--
-- 대상 계정 = ① 이메일이 e2e-…@test.com  ② 제목이 "e2e "로 시작하는 서비스의 사장님  ③ 제목이 "e2e "로 시작하는 요청의 작성자
--   (11/11 통합테스트 계정은 이메일 규칙이 달라 ①만으로는 빠진다 — 11/15 운영 읽기: e2e 서비스 14개 / 전체 41개, e2e 요청 33개)
-- 그 계정의 서비스·요청·견적·예약·결제·리뷰·채팅·알림·키워드까지 함께 지운다.
-- 안전장치: 대상에 시연 계정(demo-…@spacehub.test)이 하나라도 섞이면 아무것도 지우지 않고 멈춘다.
-- 먼저 대상만 보고 싶으면 맨 아래 COMMIT을 ROLLBACK으로 바꿔 돌린다 (대상 계정·서비스 목록이 출력된다).
BEGIN;
CREATE TEMP TABLE t_users AS
  SELECT user_id FROM users WHERE email LIKE 'e2e-%@test.com'
  UNION SELECT host_id FROM host_services WHERE title LIKE 'e2e %'
  UNION SELECT user_id FROM posts WHERE title LIKE 'e2e %';

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM users WHERE user_id IN (SELECT user_id FROM t_users) AND email LIKE 'demo-%') THEN
    RAISE EXCEPTION '시연 계정이 대상에 들어 있어요 — 중단';
  END IF;
END $$;

CREATE TEMP TABLE t_services AS SELECT service_id FROM host_services WHERE host_id IN (SELECT user_id FROM t_users);
CREATE TEMP TABLE t_options AS SELECT option_id FROM service_options WHERE service_id IN (SELECT service_id FROM t_services);
CREATE TEMP TABLE t_posts AS SELECT post_id FROM posts WHERE user_id IN (SELECT user_id FROM t_users);
CREATE TEMP TABLE t_quotes AS SELECT quote_id FROM quotes WHERE host_id IN (SELECT user_id FROM t_users) OR post_id IN (SELECT post_id FROM t_posts);
CREATE TEMP TABLE t_res AS SELECT reservation_id FROM reservations WHERE guest_id IN (SELECT user_id FROM t_users) OR option_id IN (SELECT option_id FROM t_options) OR quote_id IN (SELECT quote_id FROM t_quotes);
CREATE TEMP TABLE t_rooms AS SELECT chatroom_id FROM chatrooms WHERE guest_id IN (SELECT user_id FROM t_users) OR host_id IN (SELECT user_id FROM t_users) OR post_id IN (SELECT post_id FROM t_posts) OR quote_id IN (SELECT quote_id FROM t_quotes);

-- 지울 대상 (눈으로 확인)
SELECT user_id, email, name FROM users WHERE user_id IN (SELECT user_id FROM t_users) ORDER BY user_id;
SELECT service_id, title FROM host_services WHERE service_id IN (SELECT service_id FROM t_services) ORDER BY service_id;
SELECT (SELECT count(*) FROM t_users) AS users, (SELECT count(*) FROM t_services) AS services, (SELECT count(*) FROM t_posts) AS posts,
       (SELECT count(*) FROM t_quotes) AS quotes, (SELECT count(*) FROM t_res) AS reservations, (SELECT count(*) FROM t_rooms) AS chatrooms;

DELETE FROM payments WHERE reservation_id IN (SELECT reservation_id FROM t_res);
DELETE FROM reviews WHERE reservation_id IN (SELECT reservation_id FROM t_res) OR guest_id IN (SELECT user_id FROM t_users) OR host_id IN (SELECT user_id FROM t_users);
DELETE FROM messages WHERE chatroom_id IN (SELECT chatroom_id FROM t_rooms);
DELETE FROM chatrooms WHERE chatroom_id IN (SELECT chatroom_id FROM t_rooms);
DELETE FROM reservations WHERE reservation_id IN (SELECT reservation_id FROM t_res);
DELETE FROM quotes WHERE quote_id IN (SELECT quote_id FROM t_quotes);
DELETE FROM wishes WHERE user_id IN (SELECT user_id FROM t_users) OR service_id IN (SELECT service_id FROM t_services) OR post_id IN (SELECT post_id FROM t_posts);
-- 대상 계정의 알림 + 다른 사람(시연 사장님 등)에게 간 알림 중 지워질 것을 가리키는 알림 (눌러도 갈 곳이 없어진다)
DELETE FROM notifications WHERE user_id IN (SELECT user_id FROM t_users)
   OR (target_type = 'POST' AND target_id IN (SELECT post_id FROM t_posts))
   OR (target_type = 'SERVICE' AND target_id IN (SELECT service_id FROM t_services))
   OR (target_type = 'RESERVATION' AND target_id IN (SELECT reservation_id FROM t_res))
   OR (target_type = 'CHAT_ROOM' AND target_id IN (SELECT chatroom_id FROM t_rooms));
DELETE FROM refresh_tokens WHERE user_id IN (SELECT user_id FROM t_users);
DELETE FROM post_drafts WHERE user_id IN (SELECT user_id FROM t_users);
DELETE FROM match_requests WHERE guest_id IN (SELECT user_id FROM t_users);
DELETE FROM keyword_alerts WHERE user_id IN (SELECT user_id FROM t_users); -- V21에서 생긴 표 — 빠져 있으면 users 삭제가 FK 오류로 전부 되돌려진다
DELETE FROM posts WHERE post_id IN (SELECT post_id FROM t_posts);
DELETE FROM service_options WHERE option_id IN (SELECT option_id FROM t_options); -- 옵션 사진·편의시설은 ON DELETE CASCADE
DELETE FROM host_services WHERE service_id IN (SELECT service_id FROM t_services); -- 서비스 사진은 ON DELETE CASCADE
DELETE FROM users WHERE user_id IN (SELECT user_id FROM t_users);
COMMIT;
