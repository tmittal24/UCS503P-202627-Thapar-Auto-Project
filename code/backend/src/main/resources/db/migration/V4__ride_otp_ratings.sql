-- Rapido-style ride features: boarding OTP, an ONBOARD state, ratings, and a
-- cancellation timestamp.

ALTER TABLE bookings ADD COLUMN otp          VARCHAR(4)   NULL;
ALTER TABLE bookings ADD COLUMN boarded_at   DATETIME(6)  NULL;
ALTER TABLE bookings ADD COLUMN cancelled_at DATETIME(6)  NULL;
ALTER TABLE bookings ADD COLUMN rating       INT          NULL;
ALTER TABLE bookings ADD COLUMN feedback     VARCHAR(300) NULL;
ALTER TABLE bookings ADD COLUMN rated_at     DATETIME(6)  NULL;

-- ONBOARD sits between PAID and COMPLETED: the driver has checked the rider's
-- OTP and the ride has started. (DROP CONSTRAINT needs MySQL 8.0.19+.)
ALTER TABLE bookings DROP CONSTRAINT ck_bookings_status;
ALTER TABLE bookings ADD CONSTRAINT ck_bookings_status
    CHECK (status IN ('PENDING', 'PAID', 'ONBOARD', 'COMPLETED', 'CANCELLED'));
ALTER TABLE bookings ADD CONSTRAINT ck_bookings_rating
    CHECK (rating IS NULL OR (rating >= 1 AND rating <= 5));
