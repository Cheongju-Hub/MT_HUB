-- 프론트 연동 테스트(backend_e2e_test.dart)가 개발 DB에 남긴 e2e-*@test.com 계정과 관련 데이터를 모두 지운다.
-- 사용: psql -U postgres -h localhost -d mt_hub -f frontend/test/cleanup_e2e.sql
-- ⚠ 개발 DB 전용. 이메일이 e2e-로 시작하는 계정만 대상이다.
BEGIN;
CREATE TEMP TABLE t_users AS SELECT user_id FROM users WHERE email LIKE 'e2e-%@test.com';
CREATE TEMP TABLE t_services AS SELECT service_id FROM host_services WHERE host_id IN (SELECT user_id FROM t_users);
CREATE TEMP TABLE t_options AS SELECT option_id FROM service_options WHERE service_id IN (SELECT service_id FROM t_services);
CREATE TEMP TABLE t_posts AS SELECT post_id FROM posts WHERE user_id IN (SELECT user_id FROM t_users);
CREATE TEMP TABLE t_quotes AS SELECT quote_id FROM quotes WHERE host_id IN (SELECT user_id FROM t_users) OR post_id IN (SELECT post_id FROM t_posts);
CREATE TEMP TABLE t_res AS SELECT reservation_id FROM reservations WHERE guest_id IN (SELECT user_id FROM t_users) OR option_id IN (SELECT option_id FROM t_options) OR quote_id IN (SELECT quote_id FROM t_quotes);
CREATE TEMP TABLE t_rooms AS SELECT chatroom_id FROM chatrooms WHERE guest_id IN (SELECT user_id FROM t_users) OR host_id IN (SELECT user_id FROM t_users) OR post_id IN (SELECT post_id FROM t_posts);

DELETE FROM payments WHERE reservation_id IN (SELECT reservation_id FROM t_res);
DELETE FROM reviews WHERE reservation_id IN (SELECT reservation_id FROM t_res) OR guest_id IN (SELECT user_id FROM t_users) OR host_id IN (SELECT user_id FROM t_users);
DELETE FROM messages WHERE chatroom_id IN (SELECT chatroom_id FROM t_rooms);
DELETE FROM chatrooms WHERE chatroom_id IN (SELECT chatroom_id FROM t_rooms);
DELETE FROM reservations WHERE reservation_id IN (SELECT reservation_id FROM t_res);
DELETE FROM quotes WHERE quote_id IN (SELECT quote_id FROM t_quotes);
DELETE FROM wishes WHERE user_id IN (SELECT user_id FROM t_users) OR service_id IN (SELECT service_id FROM t_services) OR post_id IN (SELECT post_id FROM t_posts);
DELETE FROM notifications WHERE user_id IN (SELECT user_id FROM t_users);
DELETE FROM refresh_tokens WHERE user_id IN (SELECT user_id FROM t_users);
DELETE FROM post_drafts WHERE user_id IN (SELECT user_id FROM t_users);
DELETE FROM match_requests WHERE guest_id IN (SELECT user_id FROM t_users);
DELETE FROM posts WHERE post_id IN (SELECT post_id FROM t_posts);
DELETE FROM service_options WHERE option_id IN (SELECT option_id FROM t_options);
DELETE FROM host_services WHERE service_id IN (SELECT service_id FROM t_services);
DELETE FROM users WHERE user_id IN (SELECT user_id FROM t_users);
COMMIT;
