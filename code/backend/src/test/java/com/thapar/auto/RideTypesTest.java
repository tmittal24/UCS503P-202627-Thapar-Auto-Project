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

import static org.junit.jupiter.api.Assertions.*;

/** Shared vs private rides, and the driver online/offline switch. */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:ridetypesdb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class RideTypesTest {

    @Autowired TestRestTemplate rest;
    @Autowired com.thapar.auto.repository.BookingRepository bookings;
    @Autowired com.thapar.auto.repository.AutoRepository autos;
    @Autowired com.thapar.auto.repository.DriverRepository drivers;
    @Autowired com.thapar.auto.repository.StudentRepository students;
    @Autowired com.thapar.auto.repository.AuthSessionRepository sessions;

    private int seq = 0;

    @BeforeEach
    void reset() {
        bookings.deleteAll(); autos.deleteAll(); drivers.deleteAll(); sessions.deleteAll(); students.deleteAll();
        rest.getRestTemplate().setRequestFactory(new org.springframework.http.client.JdkClientHttpRequestFactory());
    }

    private HttpHeaders auth(String t) {
        HttpHeaders h = new HttpHeaders();
        h.setContentType(MediaType.APPLICATION_JSON);
        if (t != null) h.setBearerAuth(t);
        return h;
    }

    private ResponseEntity<Map> post(String path, Object body, String token) {
        return rest.exchange(path, HttpMethod.POST, new HttpEntity<>(body, auth(token)), Map.class);
    }

    private String driver(int capacity) {
        seq++;
        return (String) post("/api/auth/driver/register", Map.of("name", "D" + seq,
                "phone", String.format("96%08d", seq), "password", "driver-pass-1", "capacity", capacity), null)
                .getBody().get("sessionToken");
    }

    private String student() {
        seq++;
        return (String) post("/api/auth/student/register", Map.of("name", "S" + seq,
                "email", "s" + seq + "_be24@thapar.edu", "password", "student-pass-1"), null)
                .getBody().get("sessionToken");
    }

    @Test
    @DisplayName("a private ride takes the whole auto at the flat fare, and nobody is pooled onto it")
    void privateRide() {
        driver(4);
        driver(4);
        String a = student(), b = student();

        ResponseEntity<Map> priv = post("/api/bookings", Map.of("pickupId", "loc-main-gate",
                "dropId", "loc-library", "seats", 1, "rideType", "PRIVATE"), a);
        assertEquals(HttpStatus.OK, priv.getStatusCode(), String.valueOf(priv.getBody()));
        assertEquals("PRIVATE", priv.getBody().get("rideType"));
        assertEquals(40, priv.getBody().get("fare"));
        assertEquals(4, priv.getBody().get("seats"), "a private ride holds every seat");

        // same route, shared: must get the OTHER auto, not join the private one
        ResponseEntity<Map> shared = post("/api/bookings", Map.of("pickupId", "loc-hostel-a",
                "dropId", "loc-library", "seats", 1), b);
        assertEquals(HttpStatus.OK, shared.getStatusCode());
        assertNotEquals(priv.getBody().get("autoId"), shared.getBody().get("autoId"));
        assertEquals(false, shared.getBody().get("pooled"));
        assertEquals("SHARED", shared.getBody().get("rideType"));
    }

    @Test
    @DisplayName("an offline driver is never dispatched, and coming back online re-joins the queue")
    void offlineDriverSkipped() {
        String d = driver(4);
        String s = student();

        ResponseEntity<Map> off = post("/api/autos/mine/online", Map.of("online", false), d);
        assertEquals(HttpStatus.OK, off.getStatusCode());
        assertEquals(false, off.getBody().get("online"));

        assertEquals(HttpStatus.CONFLICT, post("/api/bookings", Map.of("pickupId", "loc-main-gate",
                "dropId", "loc-library", "seats", 1), s).getStatusCode(), "the only auto is offline");

        post("/api/autos/mine/online", Map.of("online", true), d);
        assertEquals(HttpStatus.OK, post("/api/bookings", Map.of("pickupId", "loc-main-gate",
                "dropId", "loc-library", "seats", 1), s).getStatusCode());
    }

    @Test
    @DisplayName("a driver can't go offline in the middle of a trip")
    void noOfflineMidTrip() {
        String d = driver(4);
        post("/api/bookings", Map.of("pickupId", "loc-main-gate", "dropId", "loc-library", "seats", 1), student());
        assertEquals(HttpStatus.CONFLICT, post("/api/autos/mine/online", Map.of("online", false), d).getStatusCode());
    }

    @Test
    @DisplayName("an unknown ride type is a 400")
    void badRideType() {
        driver(4);
        assertEquals(HttpStatus.BAD_REQUEST, post("/api/bookings", Map.of("pickupId", "loc-main-gate",
                "dropId", "loc-library", "seats", 1, "rideType", "HELICOPTER"), student()).getStatusCode());
    }
}
