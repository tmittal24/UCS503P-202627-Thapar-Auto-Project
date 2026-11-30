package com.thapar.auto.service;

import com.thapar.auto.domain.Booking;
import com.thapar.auto.domain.Driver;
import com.thapar.auto.exception.NotFoundException;
import com.thapar.auto.repository.AutoRepository;
import com.thapar.auto.repository.BookingRepository;
import com.thapar.auto.domain.Auto;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class BookingService {

    private final BookingRepository bookings;
    private final AutoRepository autos;

    public BookingService(BookingRepository bookings, AutoRepository autos) {
        this.bookings = bookings;
        this.autos = autos;
    }

    /**
     * Loads a booking the caller owns.
     *
     * A booking belonging to someone else is reported as "not found" rather
     * than "forbidden": a 403 would confirm that the id exists, which is itself
     * a disclosure.
     */
    @Transactional(readOnly = true)
    public Booking getOwned(String bookingId, String studentId) {
        return bookings.findById(bookingId)
                .filter(b -> b.belongsTo(studentId))
                .orElseThrow(() -> new NotFoundException("Booking not found"));
    }

    /**
     * The driver assigned to a booking the caller owns.
     *
     * A rider needs their driver's name, vehicle and UPI code, but should not be
     * able to enumerate autos or drivers to get it -- so this is reached through
     * the booking, and the same ownership check applies.
     */
    @Transactional(readOnly = true)
    public Driver driverForBooking(String bookingId, String studentId) {
        return getOwned(bookingId, studentId).getAuto().getDriver();
    }

    /** The rider rates their driver, once, after the ride is completed. */
    @Transactional
    public Booking rate(String bookingId, String studentId, int stars, String feedback) {
        Booking booking = getOwned(bookingId, studentId);
        booking.rate(stars, feedback);
        return booking;
    }

    @Transactional(readOnly = true)
    public List<Booking> historyFor(String studentId) {
        return bookings.findByStudentIdOrderByCreatedAtDesc(studentId);
    }

    @Transactional
    public Booking markPaid(String bookingId, String studentId) {
        Booking booking = bookings.findById(bookingId)
                .filter(b -> b.belongsTo(studentId))
                .orElseThrow(() -> new NotFoundException("Booking not found"));
        booking.markPaid();
        return booking;
    }

    @Transactional
    public Booking cancel(String bookingId, String studentId) {
        Booking booking = bookings.findById(bookingId)
                .filter(b -> b.belongsTo(studentId))
                .orElseThrow(() -> new NotFoundException("Booking not found"));
        // cancel() first: it rejects an already-cancelled booking, so the seat
        // release below can never run twice for the same booking.
        booking.cancel();

        // Re-read the auto under a write lock rather than using the association
        // from the entity graph, which was loaded with an ordinary select and
        // would let a concurrent book() lose its reservation.
        Auto auto = autos.findByIdForUpdate(booking.getAuto().getId())
                .orElseThrow(() -> new NotFoundException("Auto not found"));
        auto.releaseSeats(booking.getSeats());
        return booking;
    }
}
