package com.thapar.auto.service;

import com.thapar.auto.config.AppProperties;
import com.thapar.auto.domain.*;
import com.thapar.auto.exception.BadRequestException;
import com.thapar.auto.exception.ConflictException;
import com.thapar.auto.exception.NotFoundException;
import com.thapar.auto.repository.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Comparator;
import java.util.List;
import java.util.Optional;

/**
 * The transport domain: who travels on which auto, and what it costs.
 *
 * The rule is pooling first. A request is added to an auto already on the road
 * whenever one is going the same way with room to spare and has not yet passed
 * the pickup; only when none qualifies is a fresh auto taken off the idle
 * queue. That keeps occupancy high and the queue available for new routes.
 */
@Service
public class MatchingService {

    private final AutoRepository autos;
    private final BookingRepository bookings;
    private final LocationRepository locations;
    private final StudentRepository students;
    private final AppProperties props;

    public MatchingService(AutoRepository autos, BookingRepository bookings,
                           LocationRepository locations, StudentRepository students,
                           AppProperties props) {
        this.autos = autos;
        this.bookings = bookings;
        this.locations = locations;
        this.students = students;
        this.props = props;
    }

    public record Availability(Direction direction,
                               List<PoolableAuto> poolableAutos,
                               int idleAutosAvailable) {
        public boolean hasAnyAuto() { return !poolableAutos.isEmpty() || idleAutosAvailable > 0; }
    }

    public record PoolableAuto(String autoId, int capacity, int seatsAvailable) { }

    /** Read-only preview. Books nothing and takes no locks. */
    @Transactional(readOnly = true)
    public Availability checkAvailability(String pickupId, String dropId, int seats) {
        Trip trip = resolveTrip(pickupId, dropId, seats);

        List<PoolableAuto> poolable = autos
                .findPoolCandidates(trip.direction(), seats).stream()
                .filter(a -> a.canPickUp(trip.pickup().getStopOrder()))
                .filter(a -> a.canServeDrop(trip.dropOff().getStopOrder()))
                .map(a -> new PoolableAuto(a.getId(), a.getCapacity(), a.seatsAvailable()))
                .toList();

        int idle = autos.findIdleWithCapacity(seats).size();
        return new Availability(trip.direction(), poolable, idle);
    }

    /**
     * Creates a booking, pooling where possible.
     *
     * Runs in one transaction with the candidate autos write-locked, so two
     * students competing for the last seat are serialised rather than both
     * succeeding -- a race the prototype could lose.
     */
    @Transactional
    public Booking book(String studentId, String pickupId, String dropId, int seats) {
        return book(studentId, pickupId, dropId, seats, RideType.SHARED);
    }

    /**
     * Books a ride. SHARED pools onto a compatible auto when it can; PRIVATE
     * always takes a fresh auto from the queue and reserves every seat on it,
     * so the pooling search can never add anyone else to that trip.
     */
    @Transactional
    public Booking book(String studentId, String pickupId, String dropId, int seats, RideType rideType) {
        if (rideType == RideType.PRIVATE) return bookPrivate(studentId, pickupId, dropId);
        return bookShared(studentId, pickupId, dropId, seats);
    }

    private Booking bookPrivate(String studentId, String pickupId, String dropId) {
        Trip trip = resolveTrip(pickupId, dropId, 1);
        Student student = students.findById(studentId)
                .orElseThrow(() -> new NotFoundException("Student not found"));
        Auto auto = autos.findIdleForUpdate(1).stream().findFirst()
                .orElseThrow(() -> new ConflictException("No autos free for a private ride right now"));
        auto.dispatch(trip.direction(), trip.pickup().getStopOrder(), trip.dropOff().getStopOrder());
        auto.reserveSeats(auto.getCapacity());
        Booking booking = new Booking(student, auto, trip.pickup(), trip.dropOff(),
                auto.getCapacity(), props.getPrivateFare(), false, RideType.PRIVATE);
        return bookings.save(booking);
    }

    private Booking bookShared(String studentId, String pickupId, String dropId, int seats) {
        Trip trip = resolveTrip(pickupId, dropId, seats);

        Student student = students.findById(studentId)
                .orElseThrow(() -> new NotFoundException("Student not found"));

        Optional<Auto> pooled = autos.findPoolCandidatesForUpdate(trip.direction(), seats).stream()
                .filter(a -> a.canPickUp(trip.pickup().getStopOrder()))
                .filter(a -> a.canServeDrop(trip.dropOff().getStopOrder()))
                // Best fit: fill the most-loaded compatible auto first, so the
                // emptier ones stay free for routes nothing else can serve.
                .max(Comparator.comparingInt(Auto::getSeatsBooked));

        Auto auto;
        boolean wasPooled;

        if (pooled.isPresent()) {
            auto = pooled.get();
            auto.widenRoute(trip.pickup().getStopOrder(), trip.dropOff().getStopOrder());
            wasPooled = true;
        } else {
            auto = autos.findIdleForUpdate(seats).stream().findFirst()
                    .orElseThrow(() -> new ConflictException("No autos available right now"));
            auto.dispatch(trip.direction(),
                          trip.pickup().getStopOrder(),
                          trip.dropOff().getStopOrder());
            wasPooled = false;
        }

        auto.reserveSeats(seats);

        int fare = seats * props.getFarePerSeat();
        Booking booking = new Booking(student, auto, trip.pickup(), trip.dropOff(),
                                      seats, fare, wasPooled, RideType.SHARED);
        return bookings.save(booking);
    }

    /**
     * Closes a trip: every live booking on the auto is completed and the auto
     * returns to the back of the idle queue.
     */
    @Transactional
    public Auto completeTrip(String autoId) {
        // Locked, not a plain read: book() mutates the same row under a write
        // lock, and an unlocked reset here would silently discard a reservation
        // made microseconds earlier and strand that booking on an idle auto.
        Auto auto = autos.findByIdForUpdate(autoId)
                .orElseThrow(() -> new NotFoundException("Auto not found"));
        if (auto.isIdle()) {
            throw new ConflictException("That auto is not on a trip");
        }

        // Riders who paid (and, normally, boarded) have finished their ride.
        // A booking still PENDING was never paid, so it is cancelled rather
        // than completed: otherwise its fare would count towards the driver's
        // earnings although no money changed hands (test case TA-RIDE-007).
        bookings.findByAutoIdAndStatusIn(autoId, List.of(BookingStatus.PENDING, BookingStatus.PAID, BookingStatus.ONBOARD))
                .forEach(b -> {
                    if (b.getStatus() == BookingStatus.PENDING) b.cancel();
                    else b.markCompleted();
                });

        auto.completeTrip();
        return auto;
    }

    /**
     * 1-based position in the idle queue, or empty when the auto is on a trip.
     *
     * Takes an auto id. The prototype's only caller passed a driver id to the
     * equivalent function, so it returned null for every real driver; the
     * controller now resolves the driver's auto first.
     */
    @Transactional(readOnly = true)
    public Optional<Integer> queuePosition(String autoId) {
        Auto auto = autos.findById(autoId)
                .orElseThrow(() -> new NotFoundException("Auto not found"));
        if (!auto.isIdle()) return Optional.empty();

        List<Auto> queue = autos.findIdleQueue();
        for (int i = 0; i < queue.size(); i++) {
            if (queue.get(i).getId().equals(autoId)) return Optional.of(i + 1);
        }
        return Optional.empty();
    }

    private record Trip(Location pickup, Location dropOff, Direction direction) { }

    private Trip resolveTrip(String pickupId, String dropId, int seats) {
        if (seats < 1) throw new BadRequestException("Seat count must be at least 1");
        if (pickupId == null || dropId == null) {
            throw new BadRequestException("Pickup and drop stops are required");
        }
        if (pickupId.equals(dropId)) {
            throw new BadRequestException("Pickup and drop cannot be the same stop");
        }
        Location pickup = locations.findById(pickupId)
                .orElseThrow(() -> new NotFoundException("Unknown pickup stop"));
        Location dropOff = locations.findById(dropId)
                .orElseThrow(() -> new NotFoundException("Unknown drop stop"));

        Direction direction = pickup.getStopOrder() < dropOff.getStopOrder()
                ? Direction.FORWARD : Direction.BACKWARD;
        return new Trip(pickup, dropOff, direction);
    }
}
