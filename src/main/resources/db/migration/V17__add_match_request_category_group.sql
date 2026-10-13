-- 포괄 표현("숙소", "숙박")으로 검색했을 때의 카테고리 그룹을 매칭 요청에 함께 기록
ALTER TABLE match_requests ADD COLUMN category_group VARCHAR(50);
