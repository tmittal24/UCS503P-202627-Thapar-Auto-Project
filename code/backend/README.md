# Thapar Auto: Spring Boot API

Java 17 · Spring Boot 3.3.5 (Web, Data JPA, Validation, Security) · Flyway · MySQL 8 / H2 · Gradle 8.10

## Run

```bash
./gradlew bootRun            # dev profile: H2 in memory, demo mode on, port 8080
./gradlew test               # 40 tests
```

| Variable | Default | Meaning |
|---|---|---|
| `PORT` | 8080 | HTTP port |
| `DEMO_MODE` | true (dev) | Seed sample students/drivers and allow one-click demo sign-in |
| `CORS_ORIGINS` | localhost origins | Comma-separated allowed browser origins |
| `UPLOADS_DIR` | ./uploads | Where driver UPI QR images are stored |
| `SPRING_PROFILES_ACTIVE` | dev | Use `mysql` for MySQL with `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD` |

## Design

- **Matching** (`MatchingService`): shared bookings pool into the fullest compatible en-route auto; otherwise the longest-waiting idle auto is dispatched. Candidates are read `FOR UPDATE` inside one transaction, and `Auto` has an `@Version` column. Private bookings take a fresh auto and reserve every seat.
- **Lifecycle:** PENDING → PAID → ONBOARD → COMPLETED, or CANCELLED. Completing a trip cancels bookings never paid.
- **Ride OTP:** 4 digits from `SecureRandom`, constant-time comparison, locked after 5 wrong tries.
- **Auth:** BCrypt passwords, `@thapar.edu` emails only for students, 5 failed sign-ins → 15-minute lockout. Session tokens are 256-bit random values stored as SHA-256 hashes. Default-deny role rules.
- **Schema:** Flyway `V1`–`V5`, portable across MySQL and H2 (MySQL mode).

## Endpoints (all under `/api`)

| | |
|---|---|
| Public | `POST /auth/student/register|login`, `POST /auth/driver/register|login`, `GET /locations`, `GET /health`, `GET|POST /demo/accounts|login` (demo mode) |
| Any signed-in user | `GET /auth/me`, `POST /auth/logout`, `GET /drivers/{id}` |
| Student | `GET /availability`, `POST /bookings`, `GET /bookings/{id}`, `GET /bookings/{id}/driver`, `POST /bookings/{id}/pay|cancel|rate`, `GET /students/me/bookings` |
| Driver | `GET|PATCH /drivers/me`, `GET /drivers/me/earnings`, `POST /drivers/me/qr`, `GET /autos/mine`, `GET /autos/mine/manifest|queue-position`, `POST /autos/mine/online`, `POST /autos/mine/bookings/{id}/board`, `POST /autos/mine/complete-trip` |

Errors are always `{"error": "...", "status": n}`.

## Deploy

`Dockerfile` builds a runnable image; `../render.yaml` deploys it to Render.
