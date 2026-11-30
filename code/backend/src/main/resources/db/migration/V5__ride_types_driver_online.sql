-- Ride types (Uber/Ola style): SHARED can be pooled with other riders; PRIVATE
-- takes a whole auto. Existing bookings were all shared.
ALTER TABLE bookings ADD COLUMN ride_type VARCHAR(16) NOT NULL DEFAULT 'SHARED';
ALTER TABLE bookings ADD CONSTRAINT ck_bookings_ride_type CHECK (ride_type IN ('SHARED', 'PRIVATE'));

-- Driver availability (Rapido Captain style): an offline auto is never
-- dispatched. Everyone already registered starts online.
ALTER TABLE autos ADD COLUMN online BOOLEAN NOT NULL DEFAULT TRUE;
