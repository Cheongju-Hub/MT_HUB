ALTER TABLE service_options ADD COLUMN capacity INTEGER;
UPDATE service_options SET capacity = 1 WHERE capacity IS NULL;
ALTER TABLE service_options ALTER COLUMN capacity SET NOT NULL;
