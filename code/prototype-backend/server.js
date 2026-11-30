const express = require('express');
const cors = require('cors');
const path = require('path');
const fs = require('fs');
const multer = require('multer');
const { v4: uuid } = require('uuid');
const db = require('./db');

const {
  AuthError,
  ALLOW_INSECURE_LOGIN,
  identifyLogin,
  getOrCreateStudent,
  createSession,
  destroySession,
  bearerToken,
  requireStudent,
  pruneExpiredSessions,
} = require('./auth');

const {
  requestBooking,
  completeTrip,
  confirmPayment,
  getAvailability,
  queuePosition,
} = require('./matching');

const app = express();

// Enable CORS for Flutter Web
app.use(cors());
app.use(express.json());

// --- File uploads (driver QR codes) ---

const uploadsDir = path.join(__dirname, 'uploads');
if (!fs.existsSync(uploadsDir)) fs.mkdirSync(uploadsDir);

const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, uploadsDir),
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.jpg';
    cb(null, `${uuid()}${ext}`);
  },
});
const upload = multer({
  storage,
  limits: { fileSize: 5 * 1024 * 1024 }, // 5MB cap
});

// Serve uploaded QR images at e.g. http://<host>/uploads/<filename>
app.use('/uploads', express.static(uploadsDir));

// --- Setup / seed helpers (for demo/testing) ---

app.get('/locations', (req, res) => {
  res.json(db.prepare('SELECT * FROM locations ORDER BY stop_order').all());
});

app.post('/drivers', upload.single('qr_code'), (req, res) => {
  const { name, phone, vehicle_number } = req.body;
  const capacity = parseInt(req.body.capacity, 10);

  if (![4, 5, 7].includes(capacity)) {
    return res.status(400).json({ error: 'capacity must be 4, 5, or 7' });
  }
  if (!name || !phone) {
    return res.status(400).json({ error: 'name and phone are required' });
  }
  if (!req.file) {
    return res.status(400).json({ error: 'A UPI QR code image is required' });
  }

  const id = uuid();
  const qrCodeUrl = `/uploads/${req.file.filename}`;

  db.prepare(
    `INSERT INTO drivers (id, name, phone, capacity, vehicle_number, qr_code_url)
     VALUES (?, ?, ?, ?, ?, ?)`
  ).run(id, name, phone, capacity, vehicle_number || null, qrCodeUrl);

  const autoId = uuid();

  db.prepare(`
    INSERT INTO autos (id, driver_id, capacity, status, seats_booked, queued_at)
    VALUES (?, ?, ?, 'idle', 0, ?)
  `).run(autoId, id, capacity, Date.now());

  res.json({
    driver: { id, name, phone, capacity, vehicle_number: vehicle_number || null, qr_code_url: qrCodeUrl },
    auto_id: autoId,
  });
});

app.get('/drivers/:id', (req, res) => {
  const driver = db.prepare('SELECT * FROM drivers WHERE id = ?').get(req.params.id);
  if (!driver) {
    return res.status(404).json({ error: 'Driver not found' });
  }
  res.json(driver);
});

// --- Student login ---
//
// The client posts the Google ID token it got from sign-in; the server verifies
// it with Google before believing anything about who the user is. It used to
// take a bare `email` and trust it, which let anyone log in as any student.
app.post('/students', async (req, res) => {
  try {
    const { email, name } = await identifyLogin(req.body);
    const student = getOrCreateStudent(email, name);

    res.json({
      id: student.id,
      name: student.name,
      email: student.email,
      // Present this as `Authorization: Bearer <token>` on later calls.
      session_token: createSession(student.id),
    });
  } catch (err) {
    if (err instanceof AuthError) {
      return res.status(err.status).json({ error: err.message });
    }
    console.error('[login] unexpected failure:', err);
    res.status(500).json({ error: 'Sign-in failed, please try again' });
  }
});

app.post('/logout', (req, res) => {
  const token = bearerToken(req);
  if (token) destroySession(token);
  res.json({ ok: true });
});

/// Who the caller is, according to their session token. Handy for debugging and
/// for the client to check a restored session is still valid.
app.get('/me', requireStudent, (req, res) => {
  const { id, name, email } = req.student;
  res.json({ id, name, email });
});

// --- Core booking flow ---

app.get('/availability', (req, res) => {
  const { pickup_id, drop_id, seats } = req.query;
  const seatCount = parseInt(seats, 10) || 1;

  try {
    const result = getAvailability({
      pickupId: pickup_id,
      dropId: drop_id,
      seats: seatCount,
    });

    res.json(result);
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

// The booking is always made for whoever holds the session token. A
// `student_id` in the body is ignored, so a caller cannot book on someone
// else's account.
app.post('/bookings', requireStudent, (req, res) => {
  const { pickup_id, drop_id, seats } = req.body;

  try {
    const result = requestBooking({
      studentId: req.student.id,
      pickupId: pickup_id,
      dropId: drop_id,
      seats,
    });

    res.json(result);
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

/// A booking may only be read or paid for by the student who made it. Booking
/// ids are UUIDs, but "hard to guess" is not an access control.
function ownBookingOr404(req, res) {
  const booking = db.prepare('SELECT * FROM bookings WHERE id = ?').get(req.params.id);

  if (!booking || booking.student_id !== req.student.id) {
    // 404 rather than 403 on a mismatch: a 403 would confirm the booking exists.
    res.status(404).json({ error: 'Booking not found' });
    return null;
  }
  return booking;
}

app.post('/bookings/:id/pay', requireStudent, (req, res) => {
  if (!ownBookingOr404(req, res)) return;
  res.json(confirmPayment(req.params.id));
});

app.get('/bookings/:id', requireStudent, (req, res) => {
  const booking = ownBookingOr404(req, res);
  if (booking) res.json(booking);
});

app.get('/students/:id/bookings', requireStudent, (req, res) => {
  if (req.params.id !== req.student.id) {
    return res.status(403).json({ error: 'You can only read your own bookings' });
  }

  res.json(
    db
      .prepare(
        'SELECT * FROM bookings WHERE student_id = ? ORDER BY created_at DESC'
      )
      .all(req.student.id)
  );
});

app.post('/autos/:id/complete-trip', (req, res) => {
  const auto = completeTrip(req.params.id);
  res.json(auto);
});

// --- Visibility endpoints ---

app.get('/autos', (req, res) => {
  res.json(db.prepare('SELECT * FROM autos').all());
});

app.get('/autos/:id', (req, res) => {
  const auto = db
    .prepare('SELECT * FROM autos WHERE id = ?')
    .get(req.params.id);

  if (!auto) {
    return res.status(404).json({ error: 'Auto not found' });
  }

  res.json(auto);
});

app.get('/autos/:id/bookings', (req, res) => {
  res.json(
    db.prepare(`
      SELECT b.*, s.name AS student_name, s.email AS student_email
      FROM bookings b
      JOIN students s ON s.id = b.student_id
      WHERE b.auto_id = ?
      ORDER BY b.created_at ASC
    `).all(req.params.id)
  );
});

app.get('/autos/:id/queue-position', (req, res) => {
  res.json({
    position: queuePosition(req.params.id),
  });
});

app.get('/queue', (req, res) => {
  res.json(
    db.prepare(`
      SELECT id, driver_id, capacity
      FROM autos
      WHERE status = 'idle'
      ORDER BY queued_at ASC
    `).all()
  );
});

const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.log(
    `Thapar auto-booking prototype API running on port ${PORT}`
  );

  pruneExpiredSessions();
  setInterval(pruneExpiredSessions, 6 * 60 * 60 * 1000).unref();

  if (ALLOW_INSECURE_LOGIN) {
    console.warn(
      '\n*** ALLOW_INSECURE_LOGIN=1 — the login endpoint will accept any\n' +
      '*** @thapar.edu email with no proof of ownership. Anyone who can reach\n' +
      '*** this server can log in as any student. Local testing only.\n'
    );
  }
});