package com.thapar.auto.service;

import com.thapar.auto.config.AppProperties;
import com.thapar.auto.domain.*;
import com.thapar.auto.exception.ApiException;
import com.thapar.auto.exception.AuthException;
import com.thapar.auto.exception.BadRequestException;
import com.thapar.auto.exception.ConflictException;
import com.thapar.auto.repository.AutoRepository;
import com.thapar.auto.repository.DriverRepository;
import com.thapar.auto.repository.StudentRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Optional;
import java.util.regex.Pattern;

/**
 * Registration and sign-in for both roles, by password.
 *
 * Students identify by their @thapar.edu email, drivers by a 10-digit mobile
 * number. Passwords are stored only as BCrypt hashes, a failed sign-in says
 * nothing about which half was wrong, and repeated failures lock the account.
 */
@Service
public class AuthService {

    private static final Logger log = LoggerFactory.getLogger(AuthService.class);
    private static final Pattern EMAIL = Pattern.compile("^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$");
    private static final Pattern PHONE = Pattern.compile("^[6-9][0-9]{9}$");
    private static final String BAD_STUDENT_LOGIN = "Invalid email or password";
    private static final String BAD_DRIVER_LOGIN = "Invalid mobile number or password";

    private final StudentRepository students;
    private final DriverRepository drivers;
    private final AutoRepository autos;
    private final SessionService sessions;
    private final PasswordEncoder encoder;
    private final LoginAttemptService attempts;
    private final AppProperties props;

    /**
     * Hash of a random string, compared against when an account does not
     * exist. Running BCrypt either way makes "no such account" and "wrong
     * password" take the same time, so response timing cannot reveal which
     * emails are registered.
     */
    private final String dummyHash;

    public AuthService(StudentRepository students, DriverRepository drivers, AutoRepository autos,
                       SessionService sessions, PasswordEncoder encoder,
                       LoginAttemptService attempts, AppProperties props) {
        this.students = students;
        this.drivers = drivers;
        this.autos = autos;
        this.sessions = sessions;
        this.encoder = encoder;
        this.attempts = attempts;
        this.props = props;
        this.dummyHash = encoder.encode("timing-equaliser-" + System.nanoTime());
    }

    public record StudentLogin(Student student, String sessionToken) { }
    public record DriverLogin(Driver driver, String autoId, String sessionToken, boolean registered) { }

    // ---------------------------------------------------------------- students

    @Transactional
    public StudentLogin registerStudent(String name, String email, String password) {
        String address = normaliseEmail(email);
        requirePassword(password);
        if (name == null || name.isBlank()) throw new BadRequestException("Name is required");

        if (students.findByEmail(address).isPresent()) {
            throw new ConflictException("An account with this email already exists. Sign in instead.");
        }
        Student student = students.save(new Student(name.trim(), address, encoder.encode(password)));
        log.info("Registered student {}", student.getId());
        return new StudentLogin(student, sessions.issue(student.getId(), PrincipalType.STUDENT));
    }

    @Transactional
    public StudentLogin loginStudent(String email, String password) {
        String address = email == null ? "" : email.trim().toLowerCase();
        String key = "student:" + address;
        refuseIfLocked(key);

        Optional<Student> found = students.findByEmail(address);
        if (!passwordMatches(found.map(Student::getPasswordHash), password)) {
            attempts.recordFailure(key);
            throw new AuthException(BAD_STUDENT_LOGIN);
        }
        attempts.recordSuccess(key);
        Student student = found.get();
        return new StudentLogin(student, sessions.issue(student.getId(), PrincipalType.STUDENT));
    }

    // ----------------------------------------------------------------- drivers

    @Transactional
    public DriverLogin registerDriver(String name, String phone, String password,
                                      Integer capacity, String vehicleNumber) {
        String number = normalisePhone(phone);
        requirePassword(password);
        if (name == null || name.isBlank()) throw new BadRequestException("Name is required");
        if (capacity == null || !(capacity == 4 || capacity == 5 || capacity == 7)) {
            throw new BadRequestException("Capacity must be 4, 5 or 7");
        }
        if (drivers.findByPhone(number).isPresent()) {
            throw new ConflictException("This mobile number is already registered. Sign in instead.");
        }
        Driver driver = drivers.save(new Driver(name.trim(), number, capacity,
                blankToNull(vehicleNumber), null, encoder.encode(password)));
        Auto auto = autos.save(new Auto(driver));
        log.info("Registered driver {}", driver.getId());
        return new DriverLogin(driver, auto.getId(),
                sessions.issue(driver.getId(), PrincipalType.DRIVER), true);
    }

    @Transactional
    public DriverLogin loginDriver(String phone, String password) {
        String number = phone == null ? "" : phone.replaceAll("\\D", "");
        if (number.length() == 12 && number.startsWith("91")) number = number.substring(2);
        String key = "driver:" + number;
        refuseIfLocked(key);

        Optional<Driver> found = drivers.findByPhone(number);
        if (!passwordMatches(found.map(Driver::getPasswordHash), password)) {
            attempts.recordFailure(key);
            throw new AuthException(BAD_DRIVER_LOGIN);
        }
        attempts.recordSuccess(key);
        Driver driver = found.get();
        String autoId = autos.findByDriverId(driver.getId())
                .map(Auto::getId)
                .orElseGet(() -> autos.save(new Auto(driver)).getId());
        return new DriverLogin(driver, autoId,
                sessions.issue(driver.getId(), PrincipalType.DRIVER), false);
    }

    @Transactional
    public void logout(String token) {
        sessions.revoke(token);
    }

    // ----------------------------------------------------------------- helpers

    /** Always runs BCrypt, even for an unknown account; see {@link #dummyHash}. */
    private boolean passwordMatches(Optional<String> storedHash, String password) {
        String candidate = password == null ? "" : password;
        String hash = storedHash.filter(h -> !h.isBlank()).orElse(dummyHash);
        boolean matches = encoder.matches(candidate, hash);
        return matches && storedHash.filter(h -> !h.isBlank()).isPresent();
    }

    private void refuseIfLocked(String key) {
        long minutes = attempts.minutesLocked(key);
        if (minutes > 0) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS,
                    "Too many failed attempts. Try again in " + minutes + " minute"
                            + (minutes == 1 ? "" : "s") + ".");
        }
    }

    private String normaliseEmail(String email) {
        String address = email == null ? "" : email.trim().toLowerCase();
        if (!EMAIL.matcher(address).matches()) {
            throw new BadRequestException("Enter a valid email address");
        }
        if (!address.endsWith(props.getAllowedEmailDomain())) {
            throw new AuthException(HttpStatus.FORBIDDEN,
                    "Only " + props.getAllowedEmailDomain() + " email addresses can register");
        }
        return address;
    }

    private String normalisePhone(String phone) {
        String digits = phone == null ? "" : phone.replaceAll("\\D", "");
        if (digits.length() == 12 && digits.startsWith("91")) digits = digits.substring(2);
        if (!PHONE.matcher(digits).matches()) {
            throw new BadRequestException("Enter a valid 10-digit Indian mobile number");
        }
        return digits;
    }

    /**
     * 8 to 72 characters. The upper bound is BCrypt's: it silently ignores
     * everything past 72 bytes, so a longer password would give a false sense
     * of strength.
     */
    private void requirePassword(String password) {
        if (password == null || password.length() < 8) {
            throw new BadRequestException("Password must be at least 8 characters");
        }
        if (password.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 72) {
            throw new BadRequestException("Password must be at most 72 characters");
        }
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}
