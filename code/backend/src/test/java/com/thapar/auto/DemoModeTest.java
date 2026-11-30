package com.thapar.auto;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.*;
import org.springframework.test.context.TestPropertySource;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

/** Demo mode seeds usable data and lets each sample account in with one call. */
@TestPropertySource(properties = {
        "spring.datasource.url=jdbc:h2:mem:demodb;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "app.demo-mode=true"})
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class DemoModeTest {

    @Autowired TestRestTemplate rest;

    private HttpHeaders bearer(String token) {
        HttpHeaders h = new HttpHeaders();
        h.setContentType(MediaType.APPLICATION_JSON);
        if (token != null) h.setBearerAuth(token);
        return h;
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> demoLogin(String role, String id) {
        ResponseEntity<Map> res = rest.exchange("/api/demo/login", HttpMethod.POST,
                new HttpEntity<>(Map.of("role", role, "id", id), bearer(null)), Map.class);
        assertEquals(HttpStatus.OK, res.getStatusCode(), String.valueOf(res.getBody()));
        return res.getBody();
    }

    @Test
    @DisplayName("seeded accounts sign in with one click and see live data")
    @SuppressWarnings("unchecked")
    void demoJourney() {
        Map<String, List<Map<String, Object>>> accounts =
                rest.getForObject("/api/demo/accounts", Map.class);
        assertEquals(5, accounts.get("students").size());
        assertEquals(4, accounts.get("drivers").size());

        // Diya was pooled onto Aarav's auto by the seeder; her booking shows it.
        String diyaId = (String) accounts.get("students").stream()
                .filter(a -> a.get("name").equals("Diya Mehta")).findFirst().orElseThrow().get("id");
        String studentToken = (String) demoLogin("student", diyaId).get("sessionToken");
        List<Map<String, Object>> history = rest.exchange("/api/students/me/bookings", HttpMethod.GET,
                new HttpEntity<>(bearer(studentToken)), List.class).getBody();
        assertEquals(1, history.size());
        assertEquals(true, history.get(0).get("pooled"), "the seeded second rider must really be pooled");

        // Harjeet drives that live trip and sees both passengers.
        String harjeetId = (String) accounts.get("drivers").stream()
                .filter(a -> a.get("name").equals("Harjeet Kaur")).findFirst().orElseThrow().get("id");
        String driverToken = (String) demoLogin("driver", harjeetId).get("sessionToken");
        List<Map<String, Object>> manifest = rest.exchange("/api/autos/mine/manifest", HttpMethod.GET,
                new HttpEntity<>(bearer(driverToken)), List.class).getBody();
        assertEquals(2, manifest.size(), "Aarav and Diya should both be on Harjeet's auto");

        // Demo login issues normal tokens: role checks still apply.
        assertEquals(HttpStatus.FORBIDDEN, rest.exchange("/api/autos/mine/manifest", HttpMethod.GET,
                new HttpEntity<>(bearer(studentToken)), Map.class).getStatusCode());
    }

    @Test
    @DisplayName("demo accounts also work with the normal password sign-in")
    void demoPassword() {
        ResponseEntity<Map> res = rest.exchange("/api/auth/student/login", HttpMethod.POST,
                new HttpEntity<>(Map.of("email", "aarav_be24@thapar.edu", "password", "demo1234"),
                        bearer(null)), Map.class);
        assertEquals(HttpStatus.OK, res.getStatusCode());
    }
}
