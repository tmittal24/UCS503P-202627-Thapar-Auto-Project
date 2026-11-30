-- Portable DDL: runs unchanged on MySQL 8 and on H2 in MySQL mode.
--
-- DATETIME(6), never TIMESTAMP. With explicit_defaults_for_timestamp OFF (the
-- MySQL 8.0 default) a TIMESTAMP column declared without NULL is silently made
-- NOT NULL and auto-initialised to CURRENT_TIMESTAMP -- which would have made
-- every new booking look already paid and completed. DATETIME has no such rule
-- and (6) keeps sub-second precision, which the idle queue orders on.

CREATE TABLE locations (
    id          VARCHAR(36)  NOT NULL,
    name        VARCHAR(120) NOT NULL,
    stop_order  INT          NOT NULL,
    CONSTRAINT pk_locations PRIMARY KEY (id),
    CONSTRAINT uq_locations_stop_order UNIQUE (stop_order)
);

CREATE TABLE students (
    id          VARCHAR(36)  NOT NULL,
    name        VARCHAR(120) NOT NULL,
    email       VARCHAR(190) NOT NULL,
    created_at  DATETIME(6)  NOT NULL,
    CONSTRAINT pk_students PRIMARY KEY (id),
    -- Emails are normalised to lower case before persisting, so a plain unique
    -- constraint gives case-insensitive uniqueness without an expression index.
    CONSTRAINT uq_students_email UNIQUE (email)
);

CREATE TABLE drivers (
    id             VARCHAR(36)  NOT NULL,
    name           VARCHAR(120) NOT NULL,
    phone          VARCHAR(20)  NOT NULL,
    capacity       INT          NOT NULL,
    vehicle_number VARCHAR(32),
    qr_code_url    VARCHAR(255),
    firebase_uid   VARCHAR(128),
    created_at     DATETIME(6)  NOT NULL,
    CONSTRAINT pk_drivers PRIMARY KEY (id),
    CONSTRAINT uq_drivers_phone UNIQUE (phone),
    CONSTRAINT ck_drivers_capacity CHECK (capacity IN (4, 5, 7))
);

CREATE TABLE autos (
    id                 VARCHAR(36) NOT NULL,
    driver_id          VARCHAR(36) NOT NULL,
    capacity           INT         NOT NULL,
    status             VARCHAR(16) NOT NULL,
    seats_booked       INT         NOT NULL DEFAULT 0,
    direction          VARCHAR(16),
    start_stop_order   INT,
    current_stop_order INT,
    end_stop_order     INT,
    queued_at          DATETIME(6) NOT NULL,
    version            BIGINT      NOT NULL DEFAULT 0,
    CONSTRAINT pk_autos PRIMARY KEY (id),
    CONSTRAINT fk_autos_driver FOREIGN KEY (driver_id) REFERENCES drivers (id),
    CONSTRAINT uq_autos_driver UNIQUE (driver_id),
    CONSTRAINT ck_autos_status CHECK (status IN ('IDLE', 'ENROUTE')),
    CONSTRAINT ck_autos_seats  CHECK (seats_booked >= 0 AND seats_booked <= capacity)
);

CREATE TABLE bookings (
    id           VARCHAR(36) NOT NULL,
    student_id   VARCHAR(36) NOT NULL,
    auto_id      VARCHAR(36) NOT NULL,
    pickup_id    VARCHAR(36) NOT NULL,
    drop_id      VARCHAR(36) NOT NULL,
    seats        INT         NOT NULL,
    fare         INT         NOT NULL,
    status       VARCHAR(16) NOT NULL,
    pooled       BOOLEAN     NOT NULL DEFAULT FALSE,
    created_at   DATETIME(6) NOT NULL,
    paid_at      DATETIME(6) NULL,
    completed_at DATETIME(6) NULL,
    CONSTRAINT pk_bookings PRIMARY KEY (id),
    CONSTRAINT fk_bookings_student FOREIGN KEY (student_id) REFERENCES students (id),
    CONSTRAINT fk_bookings_auto    FOREIGN KEY (auto_id)    REFERENCES autos (id),
    CONSTRAINT fk_bookings_pickup  FOREIGN KEY (pickup_id)  REFERENCES locations (id),
    CONSTRAINT fk_bookings_drop    FOREIGN KEY (drop_id)    REFERENCES locations (id),
    CONSTRAINT ck_bookings_seats  CHECK (seats >= 1),
    CONSTRAINT ck_bookings_status CHECK (status IN ('PENDING', 'PAID', 'COMPLETED', 'CANCELLED'))
);

CREATE INDEX idx_bookings_student ON bookings (student_id);
CREATE INDEX idx_bookings_auto    ON bookings (auto_id);

CREATE TABLE auth_sessions (
    token_hash     VARCHAR(64) NOT NULL,
    principal_id   VARCHAR(36) NOT NULL,
    principal_type VARCHAR(16) NOT NULL,
    created_at     DATETIME(6) NOT NULL,
    expires_at     DATETIME(6) NOT NULL,
    CONSTRAINT pk_auth_sessions PRIMARY KEY (token_hash),
    CONSTRAINT ck_sessions_type CHECK (principal_type IN ('STUDENT', 'DRIVER'))
);

CREATE INDEX idx_sessions_principal ON auth_sessions (principal_id);
CREATE INDEX idx_sessions_expires   ON auth_sessions (expires_at);
