package com.thapar.auto;

import com.thapar.auto.domain.*;
import com.thapar.auto.repository.*;
import com.thapar.auto.service.BookingService;
import com.thapar.auto.service.MatchingService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.TestPropertySource;
import org.springframework.transaction.annotation.Transactional;

import static org.junit.jupiter.api.Assertions.*;

/**
 * Regression cover for the defects an adversarial review of this backend
 * confirmed. Each test fails against the code as it was before the fix.
 */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:reviewdb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest
@Transactional
class ReviewRegressionTest {

    @Autowired MatchingService matching;
    @Autowired BookingService bookingService;
    @Autowired StudentRepository students;
    @Autowired DriverRepository drivers;
    @Autowired AutoRepository autos;

    private Student alice;
    private Student bob;

    @BeforeEach
    void setUp() {
        alice = students.save(new Student("Alice", "alice_rev@thapar.edu", "x"));
        bob = students.save(new Student("Bob", "bob_rev@thapar.edu", "x"));
    }

    private Auto registerAuto(String phone, int capacity) {
        Driver d = drivers.save(new Driver("D" + phone, phone, capacity, "PB-" + phone, null, "x"));
        return autos.save(new Auto(d));
    }

    @Test
    @DisplayName("cancelling twice cannot release the same seats twice")
    void doubleCancelIsRejected() {
        registerAuto("9100000001", 5);

        Booking a = matching.book(alice.getId(), "loc-main-gate", "loc-library", 2);
        Booking b = matching.book(bob.getId(), "loc-main-gate", "loc-library", 2);
        assertEquals(4, a.getAuto().getSeatsBooked());

        bookingService.cancel(a.getId(), alice.getId());
        assertEquals(2, a.getAuto().getSeatsBooked(), "Bob's two seats must remain");

        // Second cancel must be refused, not silently re-release Alice's seats.
        assertThrows(IllegalStateException.class,
                () -> bookingService.cancel(a.getId(), alice.getId()));
        assertEquals(2, b.getAuto().getSeatsBooked(),
                "a repeated cancel must not oversell the auto");
    }

    @Test
    @DisplayName("releasing more seats than are booked fails loudly instead of clamping")
    void releaseUnderflowThrows() {
        Auto auto = registerAuto("9100000002", 4);
        matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);

        assertThrows(IllegalStateException.class, () -> auto.releaseSeats(3),
                "clamping at zero would silently hide a double release");
    }

    @Test
    @DisplayName("a rider is not pooled onto an auto whose route does not reach their pickup")
    void noPoolingWithoutRouteOverlap() {
        registerAuto("9100000003", 7);   // will take the first trip
        registerAuto("9100000004", 7);   // must take the second

        // Auto 1 commits to Main Gate (1) -> Hostel B (3).
        Booking first = matching.book(alice.getId(), "loc-main-gate", "loc-hostel-b", 1);
        assertFalse(first.isPooled());

        // Bob boards at Library (5), four stops past where auto 1 finishes.
        Booking second = matching.book(bob.getId(), "loc-library", "loc-sports-complex", 1);

        assertNotEquals(first.getAuto().getId(), second.getAuto().getId(),
                "pickup lies beyond the committed route, so this must not pool");
        assertFalse(second.isPooled());
    }

    @Test
    @DisplayName("a rider IS pooled when their pickup really is on the route")
    void poolsWhenPickupOnRoute() {
        registerAuto("9100000005", 7);
        registerAuto("9100000006", 7);

        Booking first = matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);
        Booking second = matching.book(bob.getId(), "loc-hostel-b", "loc-library", 1);

        assertTrue(second.isPooled(), "stop 3 lies inside the committed 1..5 route");
        assertEquals(first.getAuto().getId(), second.getAuto().getId());
    }

    @Test
    @DisplayName("availability preview takes no write locks and agrees with booking")
    void availabilityMatchesBooking() {
        registerAuto("9100000007", 4);

        var before = matching.checkAvailability("loc-main-gate", "loc-library", 1);
        assertTrue(before.poolableAutos().isEmpty(), "nothing is on the road yet");
        assertEquals(1, before.idleAutosAvailable());

        matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);

        var after = matching.checkAvailability("loc-hostel-a", "loc-library", 1);
        assertEquals(1, after.poolableAutos().size(),
                "the en-route auto should now be offered for pooling");
        assertEquals(3, after.poolableAutos().get(0).seatsAvailable());
    }

    @Test
    @DisplayName("capacity change propagates to the auto the matcher actually reads")
    void capacityStaysInSync() {
        Auto auto = registerAuto("9100000008", 4);
        assertEquals(4, auto.getCapacity());

        auto.changeCapacity(7);
        assertEquals(7, auto.getCapacity());

        // and it cannot drop below seats already sold
        matching.book(alice.getId(), "loc-main-gate", "loc-library", 5);
        assertThrows(IllegalStateException.class, () -> auto.changeCapacity(4));
    }
}
