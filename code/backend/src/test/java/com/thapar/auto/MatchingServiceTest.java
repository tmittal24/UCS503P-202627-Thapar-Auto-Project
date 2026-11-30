package com.thapar.auto;

import com.thapar.auto.domain.*;
import com.thapar.auto.exception.BadRequestException;
import com.thapar.auto.exception.ConflictException;
import com.thapar.auto.repository.*;
import com.thapar.auto.service.MatchingService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.TestPropertySource;
import org.springframework.transaction.annotation.Transactional;

import static org.junit.jupiter.api.Assertions.*;

@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:matchingdb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest
@Transactional
class MatchingServiceTest {

    @Autowired MatchingService matching;
    @Autowired StudentRepository students;
    @Autowired DriverRepository drivers;
    @Autowired AutoRepository autos;
    @Autowired BookingRepository bookings;

    private Student alice;
    private Student bob;

    @BeforeEach
    void setUp() {
        alice = students.save(new Student("Alice", "alice_be24@thapar.edu", "x"));
        bob = students.save(new Student("Bob", "bob_be24@thapar.edu", "x"));
    }

    private Auto registerAuto(String phone, int capacity) {
        Driver d = drivers.save(new Driver("Driver " + phone, phone, capacity, "PB-" + phone, null, "x"));
        return autos.save(new Auto(d));
    }

    @Test
    @DisplayName("dispatches an idle auto when nothing is on the road")
    void dispatchesIdleAuto() {
        registerAuto("9000000001", 4);

        Booking b = matching.book(alice.getId(), "loc-main-gate", "loc-library", 2);

        assertFalse(b.isPooled(), "first booking cannot be pooled");
        assertEquals(20, b.getFare(), "2 seats at 10 per seat");
        assertEquals(AutoStatus.ENROUTE, b.getAuto().getStatus());
        assertEquals(2, b.getAuto().getSeatsBooked());
        assertEquals(Direction.FORWARD, b.getAuto().getDirection());
    }

    @Test
    @DisplayName("pools a second rider onto a compatible auto instead of dispatching another")
    void poolsOntoEnrouteAuto() {
        registerAuto("9000000002", 4);
        registerAuto("9000000003", 4);

        Booking first = matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);
        Booking second = matching.book(bob.getId(), "loc-hostel-a", "loc-library", 1);

        assertTrue(second.isPooled(), "second rider should join the auto already on the road");
        assertEquals(first.getAuto().getId(), second.getAuto().getId());
        assertEquals(2, second.getAuto().getSeatsBooked());
    }

    @Test
    @DisplayName("does not pool a rider travelling the opposite way")
    void doesNotPoolOppositeDirection() {
        registerAuto("9000000004", 4);
        registerAuto("9000000005", 4);

        Booking forward = matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);
        Booking backward = matching.book(bob.getId(), "loc-library", "loc-main-gate", 1);

        assertNotEquals(forward.getAuto().getId(), backward.getAuto().getId());
        assertEquals(Direction.BACKWARD, backward.getAuto().getDirection());
    }

    @Test
    @DisplayName("refuses to oversell an auto and falls back to the idle queue")
    void doesNotOversell() {
        registerAuto("9000000006", 4);

        matching.book(alice.getId(), "loc-main-gate", "loc-library", 4);   // fills it

        // Only auto is full and none idle remain.
        assertThrows(ConflictException.class,
                () -> matching.book(bob.getId(), "loc-main-gate", "loc-library", 1));
    }

    @Test
    @DisplayName("completing a trip requeues the auto and completes its bookings")
    void completeTripRequeues() {
        Auto auto = registerAuto("9000000007", 4);

        Booking b = matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);
        Booking paid = bookings.findById(b.getId()).orElseThrow();
        paid.markPaid();                 // unpaid bookings are cancelled, not completed
        bookings.save(paid);
        matching.completeTrip(auto.getId());

        Auto refreshed = autos.findById(auto.getId()).orElseThrow();
        assertEquals(AutoStatus.IDLE, refreshed.getStatus());
        assertEquals(0, refreshed.getSeatsBooked());
        assertNull(refreshed.getDirection());
        assertEquals(BookingStatus.COMPLETED,
                bookings.findById(b.getId()).orElseThrow().getStatus(),
                "finished rides must be distinguishable from active ones");
    }

    @Test
    @DisplayName("queue position is 1-based and only defined for idle autos")
    void queuePosition() {
        Auto first = registerAuto("9000000008", 4);
        Auto second = registerAuto("9000000009", 4);

        assertEquals(1, matching.queuePosition(first.getId()).orElseThrow());
        assertEquals(2, matching.queuePosition(second.getId()).orElseThrow());

        matching.book(alice.getId(), "loc-main-gate", "loc-library", 1);
        assertTrue(matching.queuePosition(first.getId()).isEmpty(),
                "an auto on a trip has no queue position");
    }

    @Test
    @DisplayName("rejects same pickup and drop")
    void rejectsSameStops() {
        assertThrows(BadRequestException.class,
                () -> matching.book(alice.getId(), "loc-library", "loc-library", 1));
    }
}
