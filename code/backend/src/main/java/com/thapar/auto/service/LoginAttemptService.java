package com.thapar.auto.service;

import com.thapar.auto.config.AppProperties;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Locks an account after repeated wrong passwords.
 *
 * With passwords instead of Google sign-in, guessing becomes the obvious
 * attack. After max-failed-logins failures inside the lockout window the
 * account refuses further attempts until the window passes. A successful
 * sign-in clears the record.
 *
 * In-memory, so it resets on restart and is per server instance -- adequate
 * for one campus server; a multi-instance deployment would move this to a
 * shared store.
 */
@Service
public class LoginAttemptService {

    private final Map<String, Deque<Instant>> failures = new ConcurrentHashMap<>();
    private final AppProperties props;

    public LoginAttemptService(AppProperties props) {
        this.props = props;
    }

    private Duration window() { return Duration.ofMinutes(props.getLockoutMinutes()); }

    /** Minutes until the account unlocks, or 0 when it is not locked. */
    public long minutesLocked(String key) {
        Deque<Instant> recent = failures.get(key);
        if (recent == null) return 0;
        synchronized (recent) {
            prune(recent);
            if (recent.size() < props.getMaxFailedLogins()) return 0;
            Instant unlocksAt = recent.peekLast().plus(window());
            return Math.max(1, Duration.between(Instant.now(), unlocksAt).toMinutes() + 1);
        }
    }

    public void recordFailure(String key) {
        Deque<Instant> recent = failures.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (recent) {
            prune(recent);
            recent.addLast(Instant.now());
        }
    }

    public void recordSuccess(String key) {
        failures.remove(key);
    }

    private void prune(Deque<Instant> recent) {
        Instant cutoff = Instant.now().minus(window());
        while (!recent.isEmpty() && recent.peekFirst().isBefore(cutoff)) recent.pollFirst();
    }
}
