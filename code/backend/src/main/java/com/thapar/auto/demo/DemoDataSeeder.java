package com.thapar.auto.demo;

import com.thapar.auto.domain.*;
import com.thapar.auto.repository.AutoRepository;
import com.thapar.auto.repository.DriverRepository;
import com.thapar.auto.repository.StudentRepository;
import com.thapar.auto.service.BookingService;
import com.thapar.auto.service.DriverService;
import com.thapar.auto.service.MatchingService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Fills an empty database with sample people and live trips, so every screen
 * has something real to show. Runs only in demo mode and only when there are
 * no students yet, so it never touches real data.
 *
 * Trips are created through MatchingService, the same code path as the app, so
 * the pooled trip below really was pooled by the matcher, not hand-written.
 */
@Component
@ConditionalOnProperty(prefix = "app", name = "demo-mode", havingValue = "true")
public class DemoDataSeeder implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(DemoDataSeeder.class);

    /** Demo accounts also accept this password, so the normal sign-in form can be tried too. */
    public static final String DEMO_PASSWORD = "demo1234";

    private final StudentRepository students;
    private final DriverRepository drivers;
    private final AutoRepository autos;
    private final MatchingService matching;
    private final BookingService bookings;
    private final DriverService driverService;
    private final PasswordEncoder encoder;

    public DemoDataSeeder(StudentRepository students, DriverRepository drivers, AutoRepository autos,
                          MatchingService matching, BookingService bookings,
                          DriverService driverService, PasswordEncoder encoder) {
        this.students = students;
        this.drivers = drivers;
        this.autos = autos;
        this.matching = matching;
        this.bookings = bookings;
        this.driverService = driverService;
        this.encoder = encoder;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        if (students.count() > 0) {
            log.info("Demo mode: database already has students, not seeding");
            return;
        }
        String hash = encoder.encode(DEMO_PASSWORD);

        Student aarav  = students.save(new Student("Aarav Sharma",  "aarav_be24@thapar.edu",  hash));
        Student diya   = students.save(new Student("Diya Mehta",    "diya_be24@thapar.edu",   hash));
        Student kabir  = students.save(new Student("Kabir Singh",   "kabir_be23@thapar.edu",  hash));
        students.save(new Student("Ananya Gupta",  "ananya_be25@thapar.edu", hash));
        students.save(new Student("Rohan Verma",   "rohan_me24@thapar.edu",  hash));

        Auto gurpreet = register("Gurpreet Singh",  "9876543210", 4, "PB11-AU-1001", hash);
        Auto harjeet  = register("Harjeet Kaur",    "9876543211", 7, "PB11-AU-1002", hash);
        register("Manpreet Gill",   "9876543212", 5, "PB11-AU-1003", hash);
        register("Balwinder Sidhu", "9876543213", 4, "PB11-AU-1004", hash);

        // A finished ride, so trip history is not empty: Kabir rides with
        // Gurpreet (first in the queue), pays, and the trip is completed, which
        // sends Gurpreet to the back of the queue.
        Booking done = matching.book(kabir.getId(), "loc-hostel-b", "loc-sports-complex", 1);
        bookings.markPaid(done.getId(), kabir.getId());
        matching.completeTrip(gurpreet.getId());
        bookings.rate(done.getId(), kabir.getId(), 5, "Smooth ride, very polite driver");

        // A live, pooled trip: Aarav takes the next auto in the queue
        // (Harjeet's 7-seater) from Main Gate to the Library, and Diya joins
        // the same auto at Hostel A instead of getting one of her own.
        Booking first = matching.book(aarav.getId(), "loc-main-gate", "loc-library", 1);
        bookings.markPaid(first.getId(), aarav.getId());
        Booking pooled = matching.book(diya.getId(), "loc-hostel-a", "loc-library", 2);

        // Aarav has already given Harjeet his OTP and is on board; Diya, picked
        // up further along, still has hers to show.
        driverService.boardPassenger(harjeet.getDriver().getId(), first.getId(), first.getOtp());

        log.info("Demo mode: seeded 5 students, 4 drivers, a completed trip and a live pooled trip "
                + "(pooled onto the same auto: {})", pooled.getAuto().getId().equals(first.getAuto().getId()));
        log.warn("Demo mode is ON: anyone can sign in as any demo account without a password.");
    }

    private Auto register(String name, String phone, int capacity, String vehicle, String hash) {
        Driver d = drivers.save(new Driver(name, phone, capacity, vehicle, null, hash));
        return autos.save(new Auto(d));
    }
}
