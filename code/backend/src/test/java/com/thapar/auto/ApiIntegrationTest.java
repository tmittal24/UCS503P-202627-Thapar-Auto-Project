package com.thapar.auto;

import com.thapar.auto.repository.*;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.TestPropertySource;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.*;

import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

/**
 * Exercises the real HTTP stack -- security filters, validation, controllers,
 * BCrypt, lockout -- end to end. Nothing is stubbed: accounts are created
 * through the same register endpoints the app uses.
 */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:apidb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class ApiIntegrationTest {

    @Autowired TestRestTemplate rest;
    @Autowired BookingRepository bookings;
    @Autowired AutoRepository autos;
    @Autowired DriverRepository drivers;
    @Autowired StudentRepository students;
    @Autowired AuthSessionRepository sessions;

    /**
     * Each method starts from an empty slate. Without this the dispatcher could
     * hand a booking to an auto registered by an earlier test, making outcomes
     * depend on execution order. Deleted in foreign-key order.
     */
    @BeforeEach
    void reset() {
        // HttpURLConnection, TestRestTemplate's default, cannot read the body of
        // a 401 reply to a POST; java.net.http.HttpClient can.
        rest.getRestTemplate().setRequestFactory(
                new org.springframework.http.client.JdkClientHttpRequestFactory());
        bookings.deleteAll();
        autos.deleteAll();
        drivers.deleteAll();
        sessions.deleteAll();
        students.deleteAll();
    }


    private static final AtomicInteger SEQ = new AtomicInteger();

    private HttpHeaders bearer(String token) {
        HttpHeaders h = new HttpHeaders();
        h.setContentType(MediaType.APPLICATION_JSON);
        if (token != null) h.setBearerAuth(token);
        return h;
    }

    static final String PASSWORD = "correct-horse-9";

    /** Registers a fresh student through the API and returns their session token. */
    @SuppressWarnings("unchecked")
    private String signInStudent(String email, String name) {
        ResponseEntity<Map> res = rest.exchange("/api/auth/student/register", HttpMethod.POST,
                new HttpEntity<>(Map.of("name", name, "email", email, "password", PASSWORD), bearer(null)),
                Map.class);
        if (res.getStatusCode() == HttpStatus.CONFLICT) {
            res = rest.exchange("/api/auth/student/login", HttpMethod.POST,
                    new HttpEntity<>(Map.of("email", email, "password", PASSWORD), bearer(null)), Map.class);
        }
        assertEquals(HttpStatus.OK, res.getStatusCode(), "sign-in should succeed: " + res.getBody());
        return (String) res.getBody().get("sessionToken");
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> signInDriver(String phone, String name, int capacity) {
        ResponseEntity<Map> res = rest.exchange("/api/auth/driver/register", HttpMethod.POST,
                new HttpEntity<>(Map.of("name", name, "phone", phone, "password", PASSWORD,
                        "capacity", capacity, "vehicleNumber", "PB11-" + phone), bearer(null)),
                Map.class);
        assertEquals(HttpStatus.OK, res.getStatusCode(), "driver sign-in: " + res.getBody());
        return res.getBody();
    }

    /** A valid, unique 10-digit Indian mobile number for test n. */
    private static String phone(int n) {
        return String.format("98%08d", n);
    }

    private ResponseEntity<Map> post(String path, Map<String, Object> body) {
        return rest.exchange(path, HttpMethod.POST, new HttpEntity<>(body, bearer(null)), Map.class);
    }

    @Test
    @DisplayName("the bare host is public and describes the API")
    void rootIsPublic() {
        ResponseEntity<Map> res = rest.getForEntity("/", Map.class);
        assertEquals(200, res.getStatusCode().value());
        assertEquals("Thapar Auto API", res.getBody().get("service"));
    }

    @Test
    @DisplayName("only thapar.edu addresses can register")
    void rejectsOutsideDomain() {
        assertEquals(HttpStatus.FORBIDDEN, post("/api/auth/student/register",
                Map.of("name", "Outsider", "email", "someone@gmail.com", "password", PASSWORD))
                .getStatusCode());
    }

    @Test
    @DisplayName("a wrong password fails with the same message as an unknown account")
    @SuppressWarnings("unchecked")
    void wrongPasswordIsGeneric() {
        signInStudent("pw_be24@thapar.edu", "Pw");

        ResponseEntity<Map> wrong = post("/api/auth/student/login",
                Map.of("email", "pw_be24@thapar.edu", "password", "not-the-password"));
        ResponseEntity<Map> unknown = post("/api/auth/student/login",
                Map.of("email", "nobody_be24@thapar.edu", "password", "not-the-password"));

        assertEquals(HttpStatus.UNAUTHORIZED, wrong.getStatusCode());
        assertEquals(HttpStatus.UNAUTHORIZED, unknown.getStatusCode());
        assertEquals(wrong.getBody().get("error"), unknown.getBody().get("error"),
                "the message must not reveal whether the email is registered");
    }

    @Test
    @DisplayName("repeated wrong passwords lock the account")
    void lockout() {
        signInStudent("lock_be24@thapar.edu", "Lock");
        for (int i = 0; i < 5; i++) {
            post("/api/auth/student/login", Map.of("email", "lock_be24@thapar.edu", "password", "wrong-guess-" + i));
        }
        ResponseEntity<Map> locked = post("/api/auth/student/login",
                Map.of("email", "lock_be24@thapar.edu", "password", PASSWORD));
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, locked.getStatusCode(),
                "even the right password is refused while locked");
    }

    @Test
    @DisplayName("passwords are stored hashed, never in plaintext")
    void passwordIsHashed() {
        signInStudent("hash_be24@thapar.edu", "Hash");
        String stored = students.findByEmail("hash_be24@thapar.edu").orElseThrow().getPasswordHash();
        assertNotEquals(PASSWORD, stored);
        assertTrue(stored.startsWith("$2"), "expected a BCrypt hash, got " + stored);
    }

    @Test
    @DisplayName("weak passwords and duplicate accounts are rejected")
    void registrationRules() {
        assertEquals(HttpStatus.BAD_REQUEST, post("/api/auth/student/register",
                Map.of("name", "Short", "email", "short_be24@thapar.edu", "password", "1234567"))
                .getStatusCode());

        signInStudent("dupe_be24@thapar.edu", "Dupe");
        assertEquals(HttpStatus.CONFLICT, post("/api/auth/student/register",
                Map.of("name", "Dupe", "email", "dupe_be24@thapar.edu", "password", PASSWORD))
                .getStatusCode());
    }

    @Test
    @DisplayName("a driver can sign back in with phone and password")
    @SuppressWarnings("unchecked")
    void driverLogin() {
        Map<String, Object> reg = signInDriver("9876500001", "Login Driver", 4);
        ResponseEntity<Map> again = post("/api/auth/driver/login",
                Map.of("phone", "+91 98765 00001", "password", PASSWORD));
        assertEquals(HttpStatus.OK, again.getStatusCode(), String.valueOf(again.getBody()));
        assertEquals(reg.get("driverId"), again.getBody().get("driverId"));
        assertEquals(reg.get("autoId"), again.getBody().get("autoId"),
                "signing back in must return the same auto, not a new one");
    }

    @Test
    @DisplayName("signing in twice with the same email reuses one student record")
    void sameEmailOneRecord() {
        String email = "repeat_be24@thapar.edu";
        String t1 = signInStudent(email, "Repeat Student");
        String t2 = signInStudent(email, "Repeat Student");

        Map<String, Object> me1 = rest.exchange("/api/auth/me", HttpMethod.GET,
                new HttpEntity<>(bearer(t1)), Map.class).getBody();
        Map<String, Object> me2 = rest.exchange("/api/auth/me", HttpMethod.GET,
                new HttpEntity<>(bearer(t2)), Map.class).getBody();

        assertEquals(me1.get("id"), me2.get("id"), "repeat sign-in must not fork the account");
    }

    @Test
    @DisplayName("full journey: driver registers, student books, pays, driver completes the trip")
    @SuppressWarnings("unchecked")
    void fullJourney() {
        int n = SEQ.incrementAndGet();
        Map<String, Object> driver = signInDriver(phone(n), "Journey Driver", 4);
        String driverToken = (String) driver.get("sessionToken");
        assertTrue((Boolean) driver.get("newlyRegistered"));

        String studentToken = signInStudent("journey" + n + "_be24@thapar.edu", "Journey Student");

        // availability now requires a session
        ResponseEntity<Map> avail = rest.exchange(
                "/api/availability?pickupId=loc-main-gate&dropId=loc-library&seats=2",
                HttpMethod.GET, new HttpEntity<>(bearer(studentToken)), Map.class);
        assertEquals(HttpStatus.OK, avail.getStatusCode());
        assertEquals(20, avail.getBody().get("fare"), "2 seats at 10 each");

        // book
        ResponseEntity<Map> booked = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-main-gate", "dropId", "loc-library",
                        "seats", 2), bearer(studentToken)), Map.class);
        assertEquals(HttpStatus.OK, booked.getStatusCode(), "booking: " + booked.getBody());
        String bookingId = (String) booked.getBody().get("bookingId");
        assertEquals("PENDING", booked.getBody().get("status"));
        assertEquals(20, booked.getBody().get("fare"));

        // pay
        ResponseEntity<Map> paid = rest.exchange("/api/bookings/" + bookingId + "/pay",
                HttpMethod.POST, new HttpEntity<>(bearer(studentToken)), Map.class);
        assertEquals("PAID", paid.getBody().get("status"));

        // the driver sees the passenger, by name and without an email address
        ResponseEntity<List> manifest = rest.exchange("/api/autos/mine/manifest", HttpMethod.GET,
                new HttpEntity<>(bearer(driverToken)), List.class);
        assertEquals(HttpStatus.OK, manifest.getStatusCode());
        assertFalse(manifest.getBody().isEmpty(), "driver should see the booking");
        Map<String, Object> row = (Map<String, Object>) manifest.getBody().get(0);
        assertEquals("Journey Student", row.get("passengerName"));
        assertFalse(row.containsKey("passengerEmail"), "manifest must not expose email addresses");

        // completing the trip closes the booking and requeues the auto
        ResponseEntity<Map> completed = rest.exchange("/api/autos/mine/complete-trip",
                HttpMethod.POST, new HttpEntity<>(bearer(driverToken)), Map.class);
        assertEquals("IDLE", completed.getBody().get("status"));

        Map<String, Object> after = rest.exchange("/api/bookings/" + bookingId, HttpMethod.GET,
                new HttpEntity<>(bearer(studentToken)), Map.class).getBody();
        assertEquals("COMPLETED", after.get("status"),
                "a finished ride must be distinguishable from an active one");
    }

    @Test
    @DisplayName("one student cannot read or pay for another student's booking")
    @SuppressWarnings("unchecked")
    void bookingsArePrivate() {
        int n = SEQ.incrementAndGet();
        signInDriver(phone(n), "Privacy Driver", 4);

        String ownerToken = signInStudent("owner" + n + "_be24@thapar.edu", "Owner");
        String snooperToken = signInStudent("snoop" + n + "_be24@thapar.edu", "Snooper");

        ResponseEntity<Map> booked = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-main-gate", "dropId", "loc-library",
                        "seats", 1), bearer(ownerToken)), Map.class);
        String bookingId = (String) booked.getBody().get("bookingId");

        assertEquals(HttpStatus.NOT_FOUND,
                rest.exchange("/api/bookings/" + bookingId, HttpMethod.GET,
                        new HttpEntity<>(bearer(snooperToken)), Map.class).getStatusCode(),
                "404, not 403 -- a 403 would confirm the booking exists");

        assertEquals(HttpStatus.NOT_FOUND,
                rest.exchange("/api/bookings/" + bookingId + "/pay", HttpMethod.POST,
                        new HttpEntity<>(bearer(snooperToken)), Map.class).getStatusCode());
    }

    @Test
    @DisplayName("a student token cannot reach driver routes, and vice versa")
    void rolesAreSeparate() {
        int n = SEQ.incrementAndGet();
        String studentToken = signInStudent("roles" + n + "_be24@thapar.edu", "Roles");
        Map<String, Object> driver = signInDriver(phone(n), "Roles Driver", 5);
        String driverToken = (String) driver.get("sessionToken");

        assertEquals(HttpStatus.FORBIDDEN,
                rest.exchange("/api/autos/mine/manifest", HttpMethod.GET,
                        new HttpEntity<>(bearer(studentToken)), Map.class).getStatusCode(),
                "a student must not read a driver manifest");

        assertEquals(HttpStatus.FORBIDDEN,
                rest.exchange("/api/bookings", HttpMethod.POST,
                        new HttpEntity<>(Map.of("pickupId", "loc-main-gate",
                                "dropId", "loc-library", "seats", 1), bearer(driverToken)), Map.class)
                    .getStatusCode(),
                "a driver must not book a seat");
    }

    @Test
    @DisplayName("a bad query parameter is a 400, not a 500")
    @SuppressWarnings("unchecked")
    void queryParamValidation() {
        int n = SEQ.incrementAndGet();
        String token = signInStudent("param" + n + "_be24@thapar.edu", "Param");

        ResponseEntity<Map> res = rest.exchange(
                "/api/availability?pickupId=loc-main-gate&dropId=loc-library&seats=0",
                HttpMethod.GET, new HttpEntity<>(bearer(token)), Map.class);

        assertEquals(HttpStatus.BAD_REQUEST, res.getStatusCode(),
                "constraint violations on request params must not surface as 500");
        assertTrue(res.getBody().containsKey("error"));
    }

    @Test
    @DisplayName("logout revokes the token server-side")
    void logoutRevokes() {
        int n = SEQ.incrementAndGet();
        String token = signInStudent("logout" + n + "_be24@thapar.edu", "Logout");

        assertEquals(HttpStatus.OK, rest.exchange("/api/auth/me", HttpMethod.GET,
                new HttpEntity<>(bearer(token)), Map.class).getStatusCode());

        rest.exchange("/api/auth/logout", HttpMethod.POST,
                new HttpEntity<>(bearer(token)), Map.class);

        assertEquals(HttpStatus.UNAUTHORIZED, rest.exchange("/api/auth/me", HttpMethod.GET,
                new HttpEntity<>(bearer(token)), Map.class).getStatusCode(),
                "a copied token must stop working the moment the user logs out");
    }

    @Test
    @DisplayName("invalid input is rejected with a consistent JSON error")
    @SuppressWarnings("unchecked")
    void validationRejects() {
        int n = SEQ.incrementAndGet();
        String token = signInStudent("valid" + n + "_be24@thapar.edu", "Valid");

        ResponseEntity<Map> tooMany = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-main-gate", "dropId", "loc-library",
                        "seats", 99), bearer(token)), Map.class);
        assertEquals(HttpStatus.BAD_REQUEST, tooMany.getStatusCode());
        assertTrue(tooMany.getBody().containsKey("error"), "errors always carry an 'error' key");

        ResponseEntity<Map> sameStop = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-library", "dropId", "loc-library",
                        "seats", 1), bearer(token)), Map.class);
        assertEquals(HttpStatus.BAD_REQUEST, sameStop.getStatusCode());
    }
}
