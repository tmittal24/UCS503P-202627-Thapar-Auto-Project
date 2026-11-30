# Prototype backend (September 2026)

The Node.js + Express server used for the prototype demo on 29 September 2026. It is kept for the record; the final system uses the Spring Boot API in [`../backend`](../backend). The prototype report in [`../docs/prototype`](../docs/prototype) describes it.

- `server.js`: REST routes (`/locations`, `/students`, `/drivers`, `/availability`, `/bookings`, `/autos/...`)
- `matching.js`: seat pooling and the FIFO idle queue
- `db.js`: SQLite schema (6 tables) via better-sqlite3
- `auth.js`: Google ID token verification (`@thapar.edu` only) and SHA-256 hashed sessions
- `auth.test.js`: 5 token-verification cases (`node auth.test.js`)

```bash
npm install
node server.js        # creates thapar_auto.db on first run
```
