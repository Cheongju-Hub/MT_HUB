ALTER TABLE reservations ADD COLUMN cancel_reason TEXT;
ALTER TABLE reservations ADD COLUMN cancelled_by VARCHAR(10);
