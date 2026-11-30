package com.thapar.auto.web.controller;

import com.thapar.auto.domain.PrincipalType;
import com.thapar.auto.security.AuthPrincipal;
import com.thapar.auto.security.CurrentUser;
import com.thapar.auto.service.AuthService;
import com.thapar.auto.service.DriverService;
import com.thapar.auto.service.SessionService;
import com.thapar.auto.repository.StudentRepository;
import com.thapar.auto.web.dto.Requests;
import com.thapar.auto.web.dto.Responses;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private static final Pattern BEARER = Pattern.compile("^Bearer\\s+(\\S+)$", Pattern.CASE_INSENSITIVE);

    private final AuthService auth;
    private final SessionService sessions;
    private final DriverService driverService;
    private final StudentRepository students;
    private final CurrentUser currentUser;

    public AuthController(AuthService auth, SessionService sessions, DriverService driverService,
                          StudentRepository students, CurrentUser currentUser) {
        this.auth = auth;
        this.sessions = sessions;
        this.driverService = driverService;
        this.students = students;
        this.currentUser = currentUser;
    }

    @PostMapping("/student/register")
    public Responses.SessionView registerStudent(@Valid @RequestBody Requests.StudentRegister body) {
        return studentView(auth.registerStudent(body.name(), body.email(), body.password()));
    }

    @PostMapping("/student/login")
    public Responses.SessionView loginStudent(@Valid @RequestBody Requests.StudentLogin body) {
        return studentView(auth.loginStudent(body.email(), body.password()));
    }

    @PostMapping("/driver/register")
    public Responses.DriverSessionView registerDriver(@Valid @RequestBody Requests.DriverRegister body) {
        return driverView(auth.registerDriver(
                body.name(), body.phone(), body.password(), body.capacity(), body.vehicleNumber()));
    }

    @PostMapping("/driver/login")
    public Responses.DriverSessionView loginDriver(@Valid @RequestBody Requests.DriverLogin body) {
        return driverView(auth.loginDriver(body.phone(), body.password()));
    }

    private static Responses.SessionView studentView(AuthService.StudentLogin r) {
        return new Responses.SessionView(r.student().getId(), r.student().getName(),
                r.student().getEmail(), r.sessionToken());
    }

    private static Responses.DriverSessionView driverView(AuthService.DriverLogin r) {
        return new Responses.DriverSessionView(
                r.driver().getId(), r.driver().getName(), r.driver().getPhone(),
                r.autoId(), r.driver().getVehicleNumber(), r.driver().getQrCodeUrl(),
                r.sessionToken(), r.registered());
    }

    /** Validates a restored session; the client calls this on launch. */
    @GetMapping("/me")
    public Map<String, Object> me() {
        AuthPrincipal principal = currentUser.require();
        if (principal.type() == PrincipalType.STUDENT) {
            return students.findById(principal.id())
                    .<Map<String, Object>>map(s -> Map.of(
                            "role", "student", "id", s.getId(),
                            "name", s.getName(), "email", s.getEmail()))
                    .orElseThrow(() -> new com.thapar.auto.exception.AuthException(
                            "Please sign in again to continue"));
        }
        var driver = driverService.get(principal.id());
        return Map.of("role", "driver", "id", driver.getId(),
                "name", driver.getName(), "phone", driver.getPhone());
    }

    /** Revokes the presented token server-side, so a copy of it stops working. */
    @PostMapping("/logout")
    public ResponseEntity<Map<String, Object>> logout(
            @RequestHeader(value = "Authorization", required = false) String header) {
        if (header != null) {
            Matcher m = BEARER.matcher(header.trim());
            if (m.matches()) auth.logout(m.group(1));
        }
        return ResponseEntity.ok(Map.of("ok", true));
    }
}
