-- 카테고리 개편: 펜션 / 전세 버스 / 음식점 / 워크숍 / 파티룸
-- 기존 값 매핑: ACCOMMODATION -> PENSION, BUS -> CHARTER_BUS, CATERING -> RESTAURANT,
-- 대응되는 새 카테고리가 없는 EQUIPMENT / ETC 는 미분류(NULL)로 전환한다.

ALTER TABLE posts DROP CONSTRAINT ck_posts_category;
ALTER TABLE host_services DROP CONSTRAINT ck_host_services_category;

UPDATE posts SET category = CASE category
    WHEN 'ACCOMMODATION' THEN 'PENSION'
    WHEN 'BUS' THEN 'CHARTER_BUS'
    WHEN 'CATERING' THEN 'RESTAURANT'
    ELSE NULL END
WHERE category IS NOT NULL;

UPDATE host_services SET category = CASE category
    WHEN 'ACCOMMODATION' THEN 'PENSION'
    WHEN 'BUS' THEN 'CHARTER_BUS'
    WHEN 'CATERING' THEN 'RESTAURANT'
    ELSE NULL END
WHERE category IS NOT NULL;

-- 제약조건이 없는 문자열 컬럼(임시저장, 매칭 요청)도 같은 규칙으로 변환
UPDATE post_drafts SET category = CASE category
    WHEN 'ACCOMMODATION' THEN 'PENSION'
    WHEN 'BUS' THEN 'CHARTER_BUS'
    WHEN 'CATERING' THEN 'RESTAURANT'
    ELSE NULL END
WHERE category IS NOT NULL;

UPDATE match_requests SET category = CASE category
    WHEN 'ACCOMMODATION' THEN 'PENSION'
    WHEN 'BUS' THEN 'CHARTER_BUS'
    WHEN 'CATERING' THEN 'RESTAURANT'
    ELSE NULL END
WHERE category IS NOT NULL;

ALTER TABLE posts ADD CONSTRAINT ck_posts_category
    CHECK (category IN ('PENSION', 'CHARTER_BUS', 'RESTAURANT', 'WORKSHOP', 'PARTY_ROOM'));

ALTER TABLE host_services ADD CONSTRAINT ck_host_services_category
    CHECK (category IN ('PENSION', 'CHARTER_BUS', 'RESTAURANT', 'WORKSHOP', 'PARTY_ROOM'));
