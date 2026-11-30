package com.thapar.auto;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.*;
import org.springframework.test.context.TestPropertySource;

import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

/** Ride OTP, ratings, earnings and cancellation rules, over real HTTP. */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:featuresdb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class RideFeaturesTest {

    @Autowired TestRestTemplate rest;
    @Autowired com.thapar.auto.repository.BookingRepository bookings;
    @Autowired com.thapar.auto.repository.AutoRepository autos;
    @Autowired com.thapar.auto.repository.DriverRepository drivers;
    @Autowired com.thapar.auto.repository.StudentRepository students;
    @Autowired com.thapar.auto.repository.AuthSessionRepository sessions;
    private static final AtomicInteger SEQ = new AtomicInteger();

    @BeforeEach
    void client() {
        // Clean slate: otherwise a booking can be pooled onto an earlier test's
        // auto instead of the fresh driver's. Deleted in foreign-key order.
        bookings.deleteAll(); autos.deleteAll(); drivers.deleteAll(); sessions.deleteAll(); students.deleteAll();
        rest.getRestTemplate().setRequestFactory(new org.springframework.http.client.JdkClientHttpRequestFactory());
    }

    private HttpHeaders auth(String token) {
        HttpHeaders h = new HttpHeaders();
        h.setContentType(MediaType.APPLICATION_JSON);
        if (token != null) h.setBearerAuth(token);
        return h;
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> post(String path, Object body, String token) {
        return rest.exchange(path, HttpMethod.POST, new HttpEntity<>(body, auth(token)), Map.class).getBody();
    }

    private ResponseEntity<Map> postRaw(String path, Object body, String token) {
        return rest.exchange(path, HttpMethod.POST, new HttpEntity<>(body, auth(token)), Map.class);
    }

    /** Fresh driver + student with one booking on that driver's auto. */
    private record Ride(String studentToken, String driverToken, String bookingId, String otp) { }

    private Ride newRide() {
        int n = SEQ.incrementAndGet();
        String driverToken = (String) post("/api/auth/driver/register", Map.of(
                "name", "Driver " + n, "phone", String.format("97%08d", n), "password", "driver-pass-1",
                "capacity", 4), null).get("sessionToken");
        String studentToken = (String) post("/api/auth/student/register", Map.of(
                "name", "Rider " + n, "email", "rider" + n + "_be24@thapar.edu", "password", "rider-pass-1"),
                null).get("sessionToken");
        Map<String, Object> booking = post("/api/bookings",
                Map.of("pickupId", "loc-main-gate", "dropId", "loc-library", "seats", 2), studentToken);
        return new Ride(studentToken, driverToken, (String) booking.get("bookingId"), (String) booking.get("otp"));
    }

    @Test
    @DisplayName("a booking comes with a 4-digit OTP that the driver's manifest never shows")
    @SuppressWarnings("unchecked")
    void otpIssuedButHiddenFromDriver() {
        Ride r = newRide();
        assertNotNull(r.otp());
        assertTrue(r.otp().matches("\\d{4}"));

        var manifest = rest.exchange("/api/autos/mine/manifest", HttpMethod.GET,
                new HttpEntity<>(auth(r.driverToken())), java.util.List.class).getBody();
        assertFalse(manifest.toString().contains("otp"), "the driver must get the OTP from the rider, not the API");
    }

    @Test
    @DisplayName("driver boards a rider only with the right OTP; then the rider can't cancel")
    void boardingNeedsTheRightOtp() {
        Ride r = newRide();
        String wrong = r.otp().equals("0000") ? "1111" : "0000";

        assertEquals(HttpStatus.BAD_REQUEST, postRaw("/api/autos/mine/bookings/" + r.bookingId() + "/board",
                Map.of("otp", wrong), r.driverToken()).getStatusCode());

        ResponseEntity<Map> ok = postRaw("/api/autos/mine/bookings/" + r.bookingId() + "/board",
                Map.of("otp", r.otp()), r.driverToken());
        assertEquals(HttpStatus.OK, ok.getStatusCode(), String.valueOf(ok.getBody()));
        assertEquals("ONBOARD", ok.getBody().get("status"));

        assertEquals(HttpStatus.CONFLICT, postRaw("/api/bookings/" + r.bookingId() + "/cancel",
                Map.of(), r.studentToken()).getStatusCode(), "cannot cancel once on board");
    }

    @Test
    @DisplayName("repeated wrong OTPs lock boarding for that passenger")
    void otpGuessingIsLimited() {
        Ride r = newRide();
        String wrong = r.otp().equals("0000") ? "1111" : "0000";
        for (int i = 0; i < 5; i++) {
            postRaw("/api/autos/mine/bookings/" + r.bookingId() + "/board", Map.of("otp", wrong), r.driverToken());
        }
        ResponseEntity<Map> locked = postRaw("/api/autos/mine/bookings/" + r.bookingId() + "/board",
                Map.of("otp", r.otp()), r.driverToken());
        assertEquals(HttpStatus.BAD_REQUEST, locked.getStatusCode(), "even the right OTP is refused while locked");
    }

    @Test
    @DisplayName("ratings: only after completion, only once, and they reach the driver's average")
    void ratings() {
        Ride r = newRide();
        assertEquals(HttpStatus.CONFLICT, postRaw("/api/bookings/" + r.bookingId() + "/rate",
                Map.of("rating", 5), r.studentToken()).getStatusCode(), "not completed yet");

        post("/api/autos/mine/bookings/" + r.bookingId() + "/board", Map.of("otp", r.otp()), r.driverToken());
        post("/api/autos/mine/complete-trip", Map.of(), r.driverToken());

        assertEquals(HttpStatus.BAD_REQUEST, postRaw("/api/bookings/" + r.bookingId() + "/rate",
                Map.of("rating", 7), r.studentToken()).getStatusCode());

        ResponseEntity<Map> rated = postRaw("/api/bookings/" + r.bookingId() + "/rate",
                Map.of("rating", 4, "feedback", "On time"), r.studentToken());
        assertEquals(HttpStatus.OK, rated.getStatusCode(), String.valueOf(rated.getBody()));
        assertEquals(4, rated.getBody().get("rating"));

        assertEquals(HttpStatus.CONFLICT, postRaw("/api/bookings/" + r.bookingId() + "/rate",
                Map.of("rating", 1), r.studentToken()).getStatusCode(), "no second rating");

        Map<?, ?> earnings = rest.exchange("/api/drivers/me/earnings", HttpMethod.GET,
                new HttpEntity<>(auth(r.driverToken())), Map.class).getBody();
        assertEquals(4.0, ((Number) earnings.get("rating")).doubleValue());
        assertEquals(1, ((Number) earnings.get("ratingCount")).intValue());
    }

    @Test
    @DisplayName("earnings count completed rides only")
    void earnings() {
        Ride r = newRide();   // 2 seats, fare 20
        Map<?, ?> before = rest.exchange("/api/drivers/me/earnings", HttpMethod.GET,
                new HttpEntity<>(auth(r.driverToken())), Map.class).getBody();
        assertEquals(0, ((Number) before.get("todayEarnings")).intValue(), "unfinished rides don't count");

        post("/api/autos/mine/bookings/" + r.bookingId() + "/board", Map.of("otp", r.otp()), r.driverToken());
        post("/api/autos/mine/complete-trip", Map.of(), r.driverToken());

        Map<?, ?> after = rest.exchange("/api/drivers/me/earnings", HttpMethod.GET,
                new HttpEntity<>(auth(r.driverToken())), Map.class).getBody();
        assertEquals(20, ((Number) after.get("todayEarnings")).intValue());
        assertEquals(1, ((Number) after.get("todayRides")).intValue());
    }

    @Test
    @DisplayName("completing a trip cancels unpaid bookings and doesn't count them as earnings")
    void unpaidBookingsAreNotEarnings() {
        Ride r = newRide();   // paid below: 2 seats, fare 20
        post("/api/bookings/" + r.bookingId() + "/pay", Map.of(), r.studentToken());
        String other = (String) post("/api/auth/student/register", Map.of(
                "name", "Unpaid Rider", "email", "unpaid" + SEQ.incrementAndGet() + "_be24@thapar.edu",
                "password", "rider-pass-1"), null).get("sessionToken");
        Map<String, Object> unpaid = post("/api/bookings",
                Map.of("pickupId", "loc-main-gate", "dropId", "loc-library", "seats", 1), other);
        assertEquals(Boolean.TRUE, unpaid.get("pooled"), "joins the same auto");

        post("/api/autos/mine/bookings/" + r.bookingId() + "/board", Map.of("otp", r.otp()), r.driverToken());
        post("/api/autos/mine/complete-trip", Map.of(), r.driverToken());

        Map<?, ?> unpaidAfter = rest.exchange("/api/bookings/" + unpaid.get("bookingId"), HttpMethod.GET,
                new HttpEntity<>(auth(other)), Map.class).getBody();
        assertEquals("CANCELLED", unpaidAfter.get("status"));
        Map<?, ?> earnings = rest.exchange("/api/drivers/me/earnings", HttpMethod.GET,
                new HttpEntity<>(auth(r.driverToken())), Map.class).getBody();
        assertEquals(20, ((Number) earnings.get("todayEarnings")).intValue(), "only the paid fare counts");
    }
}
