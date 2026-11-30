const db = require('./db');
const { v4: uuid } = require('uuid');

const FARE_PER_SEAT = 10;

function getLocation(idOrId) {
  const loc = db.prepare('SELECT * FROM locations WHERE id = ?').get(idOrId);
  if (!loc) throw new Error(`Unknown location: ${idOrId}`);
  return loc;
}

// Direction: FORWARD = increasing stop_order, BACKWARD = decreasing stop_order
function directionOf(pickupOrder, dropOrder) {
  return pickupOrder < dropOrder ? 'FORWARD' : 'BACKWARD';
}

// Is `order` still ahead of the auto (i.e. not yet passed) given its direction?
function isAheadOrAt(direction, currentOrder, order) {
  return direction === 'FORWARD' ? order >= currentOrder : order <= currentOrder;
}

// Is `order` within the auto's already-committed route span?
function isWithinRoute(direction, order, startOrder, endOrder) {
  return direction === 'FORWARD'
    ? order >= startOrder && order <= endOrder
    : order <= startOrder && order >= endOrder;
}

/**
 * Find an already-dispatched (enroute) auto this request can be pooled onto.
 * Falls back to null if none fit -> caller should pull from the idle queue.
 */
function findPoolableAuto(pickup, drop, seats) {
  const direction = directionOf(pickup.stop_order, drop.stop_order);

  const candidates = db.prepare(`
    SELECT * FROM autos
    WHERE status = 'enroute'
      AND direction = ?
      AND seats_booked + ? <= capacity
  `).all(direction, seats);

  const usable = candidates.filter(auto => {
    const pickupStillAhead = isAheadOrAt(direction, auto.current_stop_order, pickup.stop_order);
    const dropOnRoute = isWithinRoute(direction, drop.stop_order, auto.start_stop_order, auto.end_stop_order)
      || (direction === 'FORWARD' && drop.stop_order >= auto.end_stop_order)
      || (direction === 'BACKWARD' && drop.stop_order <= auto.end_stop_order);
    return pickupStillAhead && dropOnRoute;
  });

  if (usable.length === 0) return null;
  usable.sort((a, b) => b.seats_booked - a.seats_booked);
  return usable[0];
}

// Same filter as findPoolableAuto, but returns ALL matches (not just the best one) —
// used by /availability so the student can see every enroute auto they could join,
// each with its own remaining-seats count.
function findAllPoolableAutos(pickup, drop, seats) {
  const direction = directionOf(pickup.stop_order, drop.stop_order);

  const candidates = db.prepare(`
    SELECT * FROM autos
    WHERE status = 'enroute'
      AND direction = ?
      AND seats_booked + ? <= capacity
  `).all(direction, seats);

  return candidates.filter(auto => {
    const pickupStillAhead = isAheadOrAt(direction, auto.current_stop_order, pickup.stop_order);
    const dropOnRoute = isWithinRoute(direction, drop.stop_order, auto.start_stop_order, auto.end_stop_order)
      || (direction === 'FORWARD' && drop.stop_order >= auto.end_stop_order)
      || (direction === 'BACKWARD' && drop.stop_order <= auto.end_stop_order);
    return pickupStillAhead && dropOnRoute;
  });
}

function popFromIdleQueue() {
  return db.prepare(`
    SELECT * FROM autos WHERE status = 'idle' ORDER BY queued_at ASC LIMIT 1
  `).get();
}

/**
 * Read-only preview of what a booking request would attach to, WITHOUT booking anything.
 * This is what the student's "pickup location" screen calls to show live options.
 */
function getAvailability({ pickupId, dropId, seats }) {
  const pickup = getLocation(pickupId);
  const drop = getLocation(dropId);
  if (pickupId === dropId) throw new Error('Pickup and drop cannot be the same stop');

  const direction = directionOf(pickup.stop_order, drop.stop_order);
  const poolable = findAllPoolableAutos(pickup, drop, seats).map(auto => ({
    auto_id: auto.id,
    capacity: auto.capacity,
    seats_available: auto.capacity - auto.seats_booked,
    status: 'enroute',
  }));

  const idleQueue = db.prepare(`
    SELECT id, capacity, queued_at FROM autos WHERE status = 'idle' AND capacity >= ? ORDER BY queued_at ASC
  `).all(seats);

  return {
    direction,
    poolable_autos: poolable,
    idle_autos_available: idleQueue.length,
    // The next idle auto is what a *new* (non-pooled) booking would be dispatched to
    next_idle_auto: idleQueue[0] || null,
  };
}

/**
 * Main entry point: request a booking.
 * Returns { booking, auto, pooled: boolean }
 */
function requestBooking({ studentId, pickupId, dropId, seats }) {
  if (pickupId === dropId) throw new Error('Pickup and drop cannot be the same stop');
  if (seats < 1) throw new Error('Invalid seat count');

  const pickup = getLocation(pickupId);
  const drop = getLocation(dropId);
  const direction = directionOf(pickup.stop_order, drop.stop_order);

  const runTx = db.transaction(() => {
    let auto = findPoolableAuto(pickup, drop, seats);
    let pooled = true;

    if (!auto) {
      auto = popFromIdleQueue();
      if (!auto) throw new Error('No autos available right now');
      if (seats > auto.capacity) throw new Error('Requested seats exceed this auto\'s capacity');
      pooled = false;

      db.prepare(`
        UPDATE autos
        SET status = 'enroute',
            direction = ?,
            start_stop_order = ?,
            current_stop_order = ?,
            end_stop_order = ?,
            seats_booked = 0
        WHERE id = ?
      `).run(direction, pickup.stop_order, pickup.stop_order, drop.stop_order, auto.id);
    } else {
      const newEnd = direction === 'FORWARD'
        ? Math.max(auto.end_stop_order, drop.stop_order)
        : Math.min(auto.end_stop_order, drop.stop_order);
      db.prepare(`UPDATE autos SET end_stop_order = ? WHERE id = ?`).run(newEnd, auto.id);
    }

    db.prepare(`UPDATE autos SET seats_booked = seats_booked + ? WHERE id = ?`).run(seats, auto.id);

    const booking = {
      id: uuid(),
      student_id: studentId,
      auto_id: auto.id,
      pickup_id: pickupId,
      drop_id: dropId,
      seats,
      fare: seats * FARE_PER_SEAT,
      payment_status: 'PENDING',
      created_at: Date.now(),
    };
    db.prepare(`
      INSERT INTO bookings (id, student_id, auto_id, pickup_id, drop_id, seats, fare, payment_status, created_at)
      VALUES (@id, @student_id, @auto_id, @pickup_id, @drop_id, @seats, @fare, @payment_status, @created_at)
    `).run(booking);

    const updatedAuto = db.prepare('SELECT * FROM autos WHERE id = ?').get(auto.id);
    return { booking, auto: updatedAuto, pooled };
  });

  return runTx();
}

/** Mark a trip complete: auto goes back to idle, joins the back of the cyclic queue. */
function completeTrip(autoId) {
  const now = Date.now();
  db.prepare(`
    UPDATE autos
    SET status = 'idle', seats_booked = 0, direction = NULL,
        start_stop_order = NULL, end_stop_order = NULL, current_stop_order = NULL,
        queued_at = ?
    WHERE id = ?
  `).run(now, autoId);
  return db.prepare('SELECT * FROM autos WHERE id = ?').get(autoId);
}

/** Mark payment as confirmed for a booking (called from a payment webhook in production). */
function confirmPayment(bookingId) {
  db.prepare(`UPDATE bookings SET payment_status = 'PAID' WHERE id = ?`).run(bookingId);
  return db.prepare('SELECT * FROM bookings WHERE id = ?').get(bookingId);
}

/** Position (1-based) of an idle auto in the cyclic queue. Null if the auto isn't idle. */
function queuePosition(autoId) {
  const auto = db.prepare('SELECT * FROM autos WHERE id = ?').get(autoId);
  if (!auto || auto.status !== 'idle') return null;
  const idleOrdered = db.prepare(`
    SELECT id FROM autos WHERE status = 'idle' ORDER BY queued_at ASC
  `).all();
  const idx = idleOrdered.findIndex(a => a.id === autoId);
  return idx === -1 ? null : idx + 1;
}

module.exports = {
  requestBooking,
  completeTrip,
  confirmPayment,
  getAvailability,
  queuePosition,
  FARE_PER_SEAT,
};
