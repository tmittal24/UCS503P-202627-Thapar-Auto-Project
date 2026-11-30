package com.thapar.auto;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.*;
import org.springframework.test.context.TestPropertySource;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

/**
 * Writes the API's real response bodies to disk as fixtures.
 *
 * The Flutter client then parses those exact files in its own test suite, so a
 * field this server renames cannot quietly break the app: whichever side moves
 * first, the other side's test fails.
 */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:contractdb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=false"})
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class ContractFixtureTest {

    private static final Path OUT =
            Path.of("..", "frontend", "test", "fixtures");   // code/backend and code/frontend are siblings

    @Autowired TestRestTemplate rest;

    private HttpHeaders bearer(String token) {
        HttpHeaders h = new HttpHeaders();
        h.setContentType(MediaType.APPLICATION_JSON);
        if (token != null) h.setBearerAuth(token);
        return h;
    }

    /** Writes a fixture with any bearer token replaced, so no token-shaped string is committed. */
    private void write(String name, String json) throws Exception {
        Files.createDirectories(OUT);
        String redacted = json.replaceAll("\"sessionToken\":\"[0-9a-f]+\"",
                "\"sessionToken\":\"redacted-test-token\"");
        Files.writeString(OUT.resolve(name), redacted);
    }

    @Test
    @DisplayName("captures every response shape the Flutter client parses")
    @SuppressWarnings("unchecked")
    void captureFixtures() throws Exception {
        // HttpURLConnection cannot read a 401 body on POST; use the JDK HttpClient.
        rest.getRestTemplate().setRequestFactory(
                new org.springframework.http.client.JdkClientHttpRequestFactory());

        // --- public ---
        ResponseEntity<String> locations =
                rest.getForEntity("/api/locations", String.class);
        assertEquals(HttpStatus.OK, locations.getStatusCode());
        write("locations.json", locations.getBody());

        // --- student register + login ---
        Map<String, Object> studentReg = Map.of("name", "Contract Student",
                "email", "contract_be24@thapar.edu", "password", "contract-pass-1");
        ResponseEntity<String> studentRegister = rest.exchange("/api/auth/student/register",
                HttpMethod.POST, new HttpEntity<>(studentReg, bearer(null)), String.class);
        assertEquals(HttpStatus.OK, studentRegister.getStatusCode(), studentRegister.getBody());
        write("student_register.json", studentRegister.getBody());

        ResponseEntity<Map> studentLogin = rest.exchange("/api/auth/student/login", HttpMethod.POST,
                new HttpEntity<>(Map.of("email", "contract_be24@thapar.edu",
                        "password", "contract-pass-1"), bearer(null)), Map.class);
        assertEquals(HttpStatus.OK, studentLogin.getStatusCode());
        write("student_login.json", new com.fasterxml.jackson.databind.ObjectMapper()
                .writeValueAsString(studentLogin.getBody()));
        String studentToken = (String) studentLogin.getBody().get("sessionToken");

        // --- driver register + login ---
        ResponseEntity<String> driverRegister = rest.exchange("/api/auth/driver/register",
                HttpMethod.POST, new HttpEntity<>(Map.of("name", "Contract Driver",
                        "phone", "9990001111", "password", "contract-pass-2", "capacity", 4,
                        "vehicleNumber", "PB11-CT-0001"), bearer(null)), String.class);
        assertEquals(HttpStatus.OK, driverRegister.getStatusCode(), driverRegister.getBody());
        write("driver_login.json", driverRegister.getBody());

        ResponseEntity<Map> driverLogin = rest.exchange("/api/auth/driver/login", HttpMethod.POST,
                new HttpEntity<>(Map.of("phone", "9990001111", "password", "contract-pass-2"),
                        bearer(null)), Map.class);
        assertEquals(HttpStatus.OK, driverLogin.getStatusCode());
        String driverToken = (String) driverLogin.getBody().get("sessionToken");

        // --- a failed sign-in ---
        ResponseEntity<String> badLogin = rest.exchange("/api/auth/student/login", HttpMethod.POST,
                new HttpEntity<>(Map.of("email", "contract_be24@thapar.edu", "password", "wrong-pass-1"),
                        bearer(null)), String.class);
        assertEquals(HttpStatus.UNAUTHORIZED, badLogin.getStatusCode());
        write("login_failed.json", badLogin.getBody());

        // --- availability ---
        ResponseEntity<String> availability = rest.exchange(
                "/api/availability?pickupId=loc-main-gate&dropId=loc-library&seats=2",
                HttpMethod.GET, new HttpEntity<>(bearer(studentToken)), String.class);
        assertEquals(HttpStatus.OK, availability.getStatusCode(), availability.getBody());
        write("availability.json", availability.getBody());

        // --- booking ---
        ResponseEntity<String> booking = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-main-gate", "dropId", "loc-library",
                        "seats", 2), bearer(studentToken)), String.class);
        assertEquals(HttpStatus.OK, booking.getStatusCode(), booking.getBody());
        write("booking.json", booking.getBody());

        String bookingId = (String) rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-main-gate", "dropId", "loc-library",
                        "seats", 1), bearer(studentToken)), Map.class).getBody().get("bookingId");

        // --- the driver assigned to that booking ---
        ResponseEntity<String> driver = rest.exchange("/api/bookings/" + bookingId + "/driver",
                HttpMethod.GET, new HttpEntity<>(bearer(studentToken)), String.class);
        assertEquals(HttpStatus.OK, driver.getStatusCode(), driver.getBody());
        write("driver.json", driver.getBody());

        // --- availability once an auto is on the road (non-empty poolableAutos) ---
        ResponseEntity<String> pooled = rest.exchange(
                "/api/availability?pickupId=loc-hostel-a&dropId=loc-library&seats=1",
                HttpMethod.GET, new HttpEntity<>(bearer(studentToken)), String.class);
        write("availability_pooled.json", pooled.getBody());

        // --- driver side ---
        ResponseEntity<String> auto = rest.exchange("/api/autos/mine", HttpMethod.GET,
                new HttpEntity<>(bearer(driverToken)), String.class);
        assertEquals(HttpStatus.OK, auto.getStatusCode(), auto.getBody());
        write("auto.json", auto.getBody());

        ResponseEntity<String> manifest = rest.exchange("/api/autos/mine/manifest",
                HttpMethod.GET, new HttpEntity<>(bearer(driverToken)), String.class);
        assertEquals(HttpStatus.OK, manifest.getStatusCode(), manifest.getBody());
        write("manifest.json", manifest.getBody());

        ResponseEntity<String> queue = rest.exchange("/api/autos/mine/queue-position",
                HttpMethod.GET, new HttpEntity<>(bearer(driverToken)), String.class);
        write("queue_position.json", queue.getBody());

        // --- an error body ---
        ResponseEntity<String> error = rest.exchange("/api/bookings", HttpMethod.POST,
                new HttpEntity<>(Map.of("pickupId", "loc-library", "dropId", "loc-library",
                        "seats", 1), bearer(studentToken)), String.class);
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        write("error.json", error.getBody());

        assertTrue(Files.exists(OUT.resolve("booking.json")));
    }
}
