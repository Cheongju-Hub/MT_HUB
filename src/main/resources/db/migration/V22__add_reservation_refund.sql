-- 예약 취소 시 환불 처리: 환불 금액/시각과 환불 결제 상태

-- 1) 예약: 환불 금액(없으면 NULL), 환불 시각, 결제 상태에 환불 상태 추가
ALTER TABLE reservations ADD COLUMN refund_amount INTEGER;
ALTER TABLE reservations ADD COLUMN refunded_at TIMESTAMP;

ALTER TABLE reservations DROP CONSTRAINT ck_reservations_payment_status;
ALTER TABLE reservations ADD CONSTRAINT ck_reservations_payment_status
    CHECK (payment_status IN ('PENDING', 'PAID', 'FAILED', 'REFUNDED', 'PARTIAL_REFUNDED'));

-- 2) 결제 주문: 환불된 금액/시각과 환불 상태
ALTER TABLE payments ADD COLUMN refunded_amount INTEGER;
ALTER TABLE payments ADD COLUMN refunded_at TIMESTAMP;

ALTER TABLE payments DROP CONSTRAINT ck_payments_status;
ALTER TABLE payments ADD CONSTRAINT ck_payments_status
    CHECK (status IN ('READY', 'PAID', 'REFUNDED', 'PARTIAL_REFUNDED'));
