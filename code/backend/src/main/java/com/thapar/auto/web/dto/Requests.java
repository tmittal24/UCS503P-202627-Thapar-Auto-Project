package com.thapar.auto.web.dto;

import jakarta.validation.constraints.*;

/** Inbound payloads. Bean Validation rejects malformed input before it reaches a service. */
public final class Requests {

    private Requests() { }

    public record StudentRegister(
            @NotBlank(message = "is required") @Size(max = 120) String name,
            @NotBlank(message = "is required") @Size(max = 190) String email,
            @NotBlank(message = "is required") String password) { }

    public record StudentLogin(
            @NotBlank(message = "is required") String email,
            @NotBlank(message = "is required") String password) { }

    public record DriverRegister(
            @NotBlank(message = "is required") @Size(max = 120) String name,
            @NotBlank(message = "is required") String phone,
            @NotBlank(message = "is required") String password,
            @NotNull(message = "is required") Integer capacity,
            @Size(max = 32, message = "must be at most 32 characters") String vehicleNumber) { }

    public record DriverLogin(
            @NotBlank(message = "is required") String phone,
            @NotBlank(message = "is required") String password) { }

    public record CreateBooking(
            @NotBlank(message = "is required") String pickupId,
            @NotBlank(message = "is required") String dropId,
            @Min(value = 1, message = "must be at least 1")
            @Max(value = 7, message = "cannot exceed 7") int seats,
            /** SHARED (default) or PRIVATE. */
            String rideType) {
        public com.thapar.auto.domain.RideType type() {
            if (rideType == null || rideType.isBlank()) return com.thapar.auto.domain.RideType.SHARED;
            try {
                return com.thapar.auto.domain.RideType.valueOf(rideType.trim().toUpperCase());
            } catch (IllegalArgumentException e) {
                throw new IllegalArgumentException("rideType must be SHARED or PRIVATE");
            }
        }
    }

    public record SetOnline(boolean online) { }

    public record UpdateDriverProfile(
            @NotBlank(message = "is required") @Size(max = 120) String name,
            @Min(4) @Max(7) int capacity,
            @Size(max = 32) String vehicleNumber) { }

    public record RateRide(
            @Min(value = 1, message = "must be 1 to 5") @Max(value = 5, message = "must be 1 to 5") int rating,
            @Size(max = 300, message = "must be at most 300 characters") String feedback) { }

    public record BoardPassenger(
            @NotBlank(message = "is required")
            @Pattern(regexp = "\\d{4}", message = "must be 4 digits") String otp) { }
}
