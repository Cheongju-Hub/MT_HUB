-- PG(토스페이먼츠)가 승인 응답으로 주는 영수증 주소
ALTER TABLE payments ADD COLUMN receipt_url VARCHAR(500);
