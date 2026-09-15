CREATE TABLE post_drafts (
    draft_id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE REFERENCES users(user_id),
    title VARCHAR(200),
    content TEXT,
    region VARCHAR(100),
    start_date DATE,
    end_date DATE,
    people_count INTEGER,
    budget INTEGER,
    category VARCHAR(50),
    created_at TIMESTAMP NOT NULL DEFAULT now(),
    updated_at TIMESTAMP NOT NULL DEFAULT now()
);
