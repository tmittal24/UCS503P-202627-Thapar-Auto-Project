package com.thapar.auto.domain;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "students")
public class Student extends BaseEntity {

    @Id
    @Column(length = 36)
    private String id;

    @Column(nullable = false, length = 120)
    private String name;

    /** Always stored lower-cased, so the unique constraint is case-insensitive. */
    @Column(nullable = false, length = 190, unique = true)
    private String email;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    /** BCrypt hash. The plaintext password is never stored or logged. */
    @Column(name = "password_hash", length = 100)
    private String passwordHash;

    protected Student() { }

    public Student(String name, String email, String passwordHash) {
        this.id = UUID.randomUUID().toString();
        this.name = name;
        this.email = email.toLowerCase();
        this.passwordHash = passwordHash;
        this.createdAt = Instant.now();
    }

    public String getId() { return id; }
    public String getName() { return name; }
    public String getEmail() { return email; }
    public Instant getCreatedAt() { return createdAt; }
    public String getPasswordHash() { return passwordHash; }

    public void rename(String newName) {
        if (newName != null && !newName.isBlank()) this.name = newName;
    }
}
