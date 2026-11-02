-- 옵션 상세 정보: 기준 인원과 편의시설 목록
ALTER TABLE service_options ADD COLUMN base_capacity INTEGER;

CREATE TABLE option_amenities (
    option_id  BIGINT      NOT NULL REFERENCES service_options(option_id) ON DELETE CASCADE,
    sort_order INTEGER     NOT NULL,
    amenity    VARCHAR(50) NOT NULL,
    PRIMARY KEY (option_id, sort_order)
);
