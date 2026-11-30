const Database = require('better-sqlite3');
const path = require('path');

const db = new Database(path.join(__dirname, 'thapar_auto.db'));

db.pragma('journal_mode = WAL');

db.exec(`
  CREATE TABLE IF NOT EXISTS locations (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    stop_order INTEGER NOT NULL
  );

  CREATE TABLE IF NOT EXISTS students (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS drivers (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    phone TEXT,
    capacity INTEGER NOT NULL,
    vehicle_number TEXT,
    qr_code_url TEXT
  );

  CREATE TABLE IF NOT EXISTS autos (
    id TEXT PRIMARY KEY,
    driver_id TEXT NOT NULL,
    capacity INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'idle',       -- 'idle' | 'enroute'
    seats_booked INTEGER NOT NULL DEFAULT 0,
    direction TEXT,                             -- 'FORWARD' | 'BACKWARD'
    start_stop_order INTEGER,
    current_stop_order INTEGER,
    end_stop_order INTEGER,
    queued_at INTEGER,
    FOREIGN KEY (driver_id) REFERENCES drivers(id)
  );

  CREATE TABLE IF NOT EXISTS bookings (
    id TEXT PRIMARY KEY,
    student_id TEXT NOT NULL,
    auto_id TEXT NOT NULL,
    pickup_id TEXT NOT NULL,
    drop_id TEXT NOT NULL,
    seats INTEGER NOT NULL,
    fare INTEGER NOT NULL,
    payment_status TEXT NOT NULL DEFAULT 'PENDING',
    created_at INTEGER NOT NULL,
    FOREIGN KEY (student_id) REFERENCES students(id),
    FOREIGN KEY (auto_id) REFERENCES autos(id),
    FOREIGN KEY (pickup_id) REFERENCES locations(id),
    FOREIGN KEY (drop_id) REFERENCES locations(id)
  );

  CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,               -- SHA-256 of the bearer token
    student_id TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    FOREIGN KEY (student_id) REFERENCES students(id)
  );

  CREATE INDEX IF NOT EXISTS idx_sessions_student ON sessions(student_id);
`);

// --- Migration: columns added to the schema after a database already existed ---
//
// CREATE TABLE IF NOT EXISTS silently does nothing when the table is already
// there, so a column added to the definitions above never reaches an existing
// thapar_auto.db. That is how qr_code_url went missing and broke driver
// registration with "table drivers has no column named qr_code_url". Declare
// later additions here and they get added on next boot.
const addedColumns = [
  ['drivers', 'qr_code_url', 'TEXT'],
];

for (const [table, column, type] of addedColumns) {
  const exists = db
    .prepare(`PRAGMA table_info(${table})`)
    .all()
    .some((c) => c.name === column);

  if (!exists) {
    db.exec(`ALTER TABLE ${table} ADD COLUMN ${column} ${type}`);
    console.log(`Added missing column ${table}.${column}.`);
  }
}

// --- Migration: one student row per email ---
//
// The prototype re-registered a student on every login, so the same person
// could hold several rows. Collapse them onto the earliest row (moving any
// bookings across) and then let the database enforce it, case-insensitively.
const hasEmailIndex = db
  .prepare('PRAGMA index_list(students)')
  .all()
  .some((i) => i.name === 'idx_students_email_unique');

if (!hasEmailIndex) {
  db.transaction(() => {
    const duplicated = db
      .prepare(
        `SELECT lower(email) AS email_key, COUNT(*) AS n
         FROM students GROUP BY lower(email) HAVING n > 1`
      )
      .all();

    for (const group of duplicated) {
      const rows = db
        .prepare('SELECT id FROM students WHERE lower(email) = ? ORDER BY rowid')
        .all(group.email_key);
      const [keep, ...discard] = rows;

      for (const row of discard) {
        db.prepare('UPDATE bookings SET student_id = ? WHERE student_id = ?').run(keep.id, row.id);
        db.prepare('DELETE FROM students WHERE id = ?').run(row.id);
      }
      console.log(
        `Merged ${discard.length} duplicate row(s) for ${group.email_key} into ${keep.id}.`
      );
    }

    // Emails are normalised to lowercase on write; the expression index makes
    // sure a stray mixed-case row can never create a second account.
    db.exec(
      'CREATE UNIQUE INDEX idx_students_email_unique ON students(lower(email))'
    );
  })();
}

// Seed a basic set of campus stops if the table is empty, so the app has
// something to show immediately. Edit/replace these with your real campus
// stop names and order whenever convenient.
const locationCount = db.prepare('SELECT COUNT(*) AS c FROM locations').get().c;

if (locationCount === 0) {
  const insertLocation = db.prepare(
    'INSERT INTO locations (id, name, stop_order) VALUES (?, ?, ?)'
  );
  const seedLocations = [
    ['loc-main-gate', 'Main Gate', 1],
    ['loc-hostel-a', 'Hostel A', 2],
    ['loc-hostel-b', 'Hostel B', 3],
    ['loc-academic-block', 'Academic Block', 4],
    ['loc-library', 'Library', 5],
    ['loc-sports-complex', 'Sports Complex', 6],
  ];
  const insertMany = db.transaction((rows) => {
    for (const row of rows) insertLocation.run(...row);
  });
  insertMany(seedLocations);
  console.log(`Seeded ${seedLocations.length} campus locations.`);
}

module.exports = db;
 