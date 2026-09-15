ALTER TABLE users ADD COLUMN provider VARCHAR(20) NOT NULL DEFAULT 'LOCAL';
ALTER TABLE users ADD COLUMN provider_id VARCHAR(100);

CREATE UNIQUE INDEX uk_users_provider_provider_id ON users (provider, provider_id) WHERE provider_id IS NOT NULL;
