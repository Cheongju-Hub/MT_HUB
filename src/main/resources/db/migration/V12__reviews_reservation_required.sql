ALTER TABLE reviews DROP CONSTRAINT fk_reviews_post;
ALTER TABLE reviews DROP COLUMN post_id;
ALTER TABLE reviews ALTER COLUMN reservation_id SET NOT NULL;
