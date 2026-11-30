package com.thapar.auto.service;

import com.thapar.auto.config.AppProperties;
import com.thapar.auto.domain.AuthSession;
import com.thapar.auto.domain.PrincipalType;
import com.thapar.auto.repository.AuthSessionRepository;
import com.thapar.auto.security.AuthPrincipal;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.MessageDigest;
import java.security.SecureRandom;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.Optional;

/** Issues, resolves and revokes opaque bearer sessions. */
@Service
public class SessionService {

    private static final Logger log = LoggerFactory.getLogger(SessionService.class);
    private static final SecureRandom RANDOM = new SecureRandom();

    private final AuthSessionRepository sessions;
    private final AppProperties props;

    public SessionService(AuthSessionRepository sessions, AppProperties props) {
        this.sessions = sessions;
        this.props = props;
    }

    /**
     * Returns the plaintext token. It is never persisted -- only its hash is --
     * so this return value is the single moment the token exists server-side.
     */
    @Transactional
    public String issue(String principalId, PrincipalType type) {
        byte[] raw = new byte[32];
        RANDOM.nextBytes(raw);
        String token = HexFormat.of().formatHex(raw);

        Instant expiresAt = Instant.now().plus(props.getSessionTtlDays(), ChronoUnit.DAYS);
        sessions.save(new AuthSession(hash(token), principalId, type, expiresAt));
        return token;
    }

    @Transactional(readOnly = true)
    public Optional<AuthPrincipal> resolve(String token) {
        return sessions.findById(hash(token))
                .filter(s -> !s.isExpired())        // expiry enforced per request, not only by the sweeper
                .map(s -> new AuthPrincipal(s.getPrincipalId(), s.getPrincipalType()));
    }

    @Transactional
    public void revoke(String token) {
        sessions.deleteById(hash(token));
    }

    @Transactional
    public void revokeAllFor(String principalId) {
        sessions.deleteByPrincipalId(principalId);
    }

    /** Hourly sweep; expired tokens are already rejected on use, this just reclaims rows. */
    @Scheduled(fixedDelay = 3_600_000L, initialDelay = 60_000L)
    @Transactional
    public void pruneExpired() {
        int removed = sessions.deleteExpired(Instant.now());
        if (removed > 0) log.info("Pruned {} expired session(s)", removed);
    }

    private static String hash(String token) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(digest.digest(token.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }
}
