ALTER TABLE wishes DROP CONSTRAINT uk_wishes_user_service;
ALTER TABLE wishes ALTER COLUMN service_id DROP NOT NULL;
ALTER TABLE wishes ADD COLUMN post_id BIGINT;

ALTER TABLE wishes ADD CONSTRAINT fk_wishes_post FOREIGN KEY (post_id) REFERENCES posts (post_id);
ALTER TABLE wishes ADD CONSTRAINT ck_wishes_target CHECK (
    (service_id IS NOT NULL AND post_id IS NULL) OR (service_id IS NULL AND post_id IS NOT NULL)
);

CREATE UNIQUE INDEX uk_wishes_user_service ON wishes (user_id, service_id) WHERE service_id IS NOT NULL;
CREATE UNIQUE INDEX uk_wishes_user_post ON wishes (user_id, post_id) WHERE post_id IS NOT NULL;
CREATE INDEX idx_wishes_post_id ON wishes (post_id);
