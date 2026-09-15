ALTER TABLE reservations ALTER COLUMN option_id DROP NOT NULL;
ALTER TABLE reservations ADD COLUMN quote_id BIGINT REFERENCES quotes(quote_id);
ALTER TABLE reservations ADD CONSTRAINT ck_reservations_source
    CHECK ((option_id IS NOT NULL) <> (quote_id IS NOT NULL));
