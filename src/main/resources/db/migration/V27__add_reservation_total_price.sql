-- 바로 예약의 결제 금액(옵션 단위 가격 × 박수/일수/인원)을 예약할 때 정해 둔다 (통합테스트 I-02)
-- 이 값이 없는 예전 예약은 지금처럼 옵션 가격 1회분이 결제 금액이다 (이미 결제한 예약의 금액이 바뀌지 않게)
ALTER TABLE reservations ADD COLUMN total_price INTEGER;
