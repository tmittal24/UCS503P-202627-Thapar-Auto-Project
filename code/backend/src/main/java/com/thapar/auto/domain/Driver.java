package com.thapar.auto.domain;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "drivers")
public class Driver extends BaseEntity {

    @Id
    @Column(length = 36)
    private String id;

    @Column(nullable = false, length = 120)
    private String name;

    @Column(nullable = false, length = 20, unique = true)
    private String phone;

    @Column(nullable = false)
    private int capacity;

    @Column(name = "vehicle_number", length = 32)
    private String vehicleNumber;

    @Column(name = "qr_code_url", length = 255)
    private String qrCodeUrl;

    /** BCrypt hash. The plaintext password is never stored or logged. */
    @Column(name = "password_hash", length = 100)
    private String passwordHash;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected Driver() { }

    public Driver(String name, String phone, int capacity, String vehicleNumber,
                  String qrCodeUrl, String passwordHash) {
        this.id = UUID.randomUUID().toString();
        this.name = name;
        this.phone = phone;
        this.capacity = capacity;
        this.vehicleNumber = vehicleNumber;
        this.qrCodeUrl = qrCodeUrl;
        this.passwordHash = passwordHash;
        this.createdAt = Instant.now();
    }

    public String getId() { return id; }
    public String getName() { return name; }
    public String getPhone() { return phone; }
    public int getCapacity() { return capacity; }
    public String getVehicleNumber() { return vehicleNumber; }
    public String getQrCodeUrl() { return qrCodeUrl; }
    public String getPasswordHash() { return passwordHash; }

    public void setQrCodeUrl(String url) { this.qrCodeUrl = url; }
    public void updateProfile(String name, int capacity, String vehicleNumber) {
        this.name = name;
        this.capacity = capacity;
        this.vehicleNumber = vehicleNumber;
    }
}
