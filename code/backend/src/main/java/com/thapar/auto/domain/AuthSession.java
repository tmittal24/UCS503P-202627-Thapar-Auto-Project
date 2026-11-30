package com.thapar.auto.domain;

import jakarta.persistence.*;
import java.time.Instant;

/**
 * A bearer session. Only the SHA-256 hash of the token is stored, so a leaked
 * database yields no usable sessions -- the plaintext token exists solely on
 * the client and in the one response that issued it.
 */
@Entity
@Table(name = "auth_sessions")
public class AuthSession extends BaseEntity {

    @Id
    @Column(name = "token_hash", length = 64)
    private String tokenHash;

    @Column(name = "principal_id", nullable = false, length = 36)
    private String principalId;

    @Enumerated(EnumType.STRING)
    @Column(name = "principal_type", nullable = false, length = 16)
    private PrincipalType principalType;

    @Column(name = "created_at", nullable = false) private Instant createdAt;
    @Column(name = "expires_at", nullable = false) private Instant expiresAt;

    protected AuthSession() { }

    public AuthSession(String tokenHash, String principalId, PrincipalType type, Instant expiresAt) {
        this.tokenHash = tokenHash;
        this.principalId = principalId;
        this.principalType = type;
        this.createdAt = Instant.now();
        this.expiresAt = expiresAt;
    }

    /** The identifier is the token hash itself. */
    @Override
    public String getId() { return tokenHash; }

    public String getTokenHash() { return tokenHash; }
    public String getPrincipalId() { return principalId; }
    public PrincipalType getPrincipalType() { return principalType; }
    public Instant getExpiresAt() { return expiresAt; }

    public boolean isExpired() { return Instant.now().isAfter(expiresAt); }
}
