package com.thapar.auto.service;

import com.thapar.auto.config.AppProperties;
import com.thapar.auto.domain.Auto;
import com.thapar.auto.domain.Booking;
import com.thapar.auto.domain.BookingStatus;
import com.thapar.auto.domain.Driver;
import com.thapar.auto.exception.BadRequestException;
import com.thapar.auto.exception.ConflictException;
import com.thapar.auto.exception.NotFoundException;
import com.thapar.auto.repository.AutoRepository;
import com.thapar.auto.repository.BookingRepository;
import com.thapar.auto.repository.DriverRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;

@Service
public class DriverService {

    private static final org.slf4j.Logger log = org.slf4j.LoggerFactory.getLogger(DriverService.class);

    private static final Set<String> ALLOWED_IMAGE_TYPES =
            Set.of("image/png", "image/jpeg", "image/webp");

    private final DriverRepository drivers;
    private final AutoRepository autos;
    private final BookingRepository bookings;
    private final AppProperties props;
    private final LoginAttemptService attempts;

    public DriverService(DriverRepository drivers, AutoRepository autos,
                         BookingRepository bookings, AppProperties props,
                         LoginAttemptService attempts) {
        this.drivers = drivers;
        this.autos = autos;
        this.bookings = bookings;
        this.props = props;
        this.attempts = attempts;
    }

    public record Rating(Double average, long count) { }

    public record Earnings(long todayEarnings, long todayRides, long totalEarnings, long totalRides,
                           Double rating, long ratingCount) { }

    @Transactional(readOnly = true)
    public Rating ratingOf(String driverId) {
        Double avg = bookings.averageRating(driverId);
        return new Rating(avg == null ? null : Math.round(avg * 10) / 10.0, bookings.ratingCount(driverId));
    }

    /** Today is measured in campus time (IST), not the server's zone. */
    @Transactional(readOnly = true)
    public Earnings earningsOf(String driverId) {
        java.time.ZoneId ist = java.time.ZoneId.of("Asia/Kolkata");
        java.time.Instant startOfToday = java.time.LocalDate.now(ist).atStartOfDay(ist).toInstant();
        Rating r = ratingOf(driverId);
        return new Earnings(
                bookings.sumCompletedFaresSince(driverId, startOfToday),
                bookings.countCompletedSince(driverId, startOfToday),
                bookings.sumCompletedFaresSince(driverId, java.time.Instant.EPOCH),
                bookings.countCompletedSince(driverId, java.time.Instant.EPOCH),
                r.average(), r.count());
    }

    /**
     * Starts a passenger's ride once the driver enters the OTP the rider shows
     * them. Five wrong codes lock that booking for a while, so the code cannot
     * simply be guessed (there are only 10,000 of them).
     */
    @Transactional
    public Booking boardPassenger(String driverId, String bookingId, String otp) {
        Auto auto = autoFor(driverId);
        Booking booking = bookings.findById(bookingId)
                .filter(b -> b.getAuto().getId().equals(auto.getId()))
                .orElseThrow(() -> new NotFoundException("That passenger is not on your auto"));

        String key = "otp:" + bookingId;
        if (attempts.minutesLocked(key) > 0) {
            throw new BadRequestException("Too many wrong OTPs for this passenger. Try again in a few minutes.");
        }
        try {
            booking.board(otp);
        } catch (IllegalArgumentException wrong) {
            attempts.recordFailure(key);
            throw new BadRequestException("Incorrect OTP. Ask the passenger to check their app.");
        }
        attempts.recordSuccess(key);
        return booking;
    }

    @Transactional(readOnly = true)
    public Driver get(String driverId) {
        return drivers.findById(driverId)
                .orElseThrow(() -> new NotFoundException("Driver not found"));
    }

    @Transactional(readOnly = true)
    public Auto autoFor(String driverId) {
        return autos.findByDriverId(driverId)
                .orElseThrow(() -> new NotFoundException("No auto registered for this driver"));
    }

    /** The manifest for the driver's own auto; never addressable by auto id from outside. */
    @Transactional(readOnly = true)
    public List<Booking> manifestFor(String driverId) {
        Auto auto = autoFor(driverId);
        return bookings.findByAutoIdAndStatusIn(auto.getId(),
                List.of(BookingStatus.PENDING, BookingStatus.PAID, BookingStatus.ONBOARD));
    }

    @Transactional
    public Auto setOnline(String driverId, boolean online) {
        Auto auto = autos.findByIdForUpdate(autoFor(driverId).getId())
                .orElseThrow(() -> new NotFoundException("No auto registered for this driver"));
        auto.setOnline(online);
        return auto;
    }

    /** Stores the driver's UPI QR image and returns the public URL. */
    @Transactional
    public String storeQrCode(String driverId, MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new BadRequestException("A UPI QR code image is required");
        }
        String declared = file.getContentType() == null
                ? "" : file.getContentType().toLowerCase(Locale.ROOT);
        if (!ALLOWED_IMAGE_TYPES.contains(declared)) {
            throw new BadRequestException("QR code must be a PNG, JPEG or WebP image");
        }
        // The declared type is just a client-supplied header. Decide from the
        // actual bytes, so arbitrary content cannot be parked under /uploads
        // and served back from our origin with an image label.
        String contentType = sniffImageType(file);
        if (contentType == null) {
            throw new BadRequestException("That file is not a valid PNG, JPEG or WebP image");
        }

        Driver driver = get(driverId);
        try {
            Path dir = Path.of(props.getUploadsDir()).toAbsolutePath().normalize();
            Files.createDirectories(dir);

            String extension = switch (contentType) {
                case "image/png" -> ".png";
                case "image/webp" -> ".webp";
                default -> ".jpg";
            };
            // Server-generated filename: a client-supplied name could contain
            // path separators and escape the uploads directory.
            String filename = UUID.randomUUID() + extension;
            Path target = dir.resolve(filename).normalize();
            if (!target.startsWith(dir)) {
                throw new BadRequestException("Invalid upload path");
            }
            try (var in = file.getInputStream()) {
                Files.copy(in, target, StandardCopyOption.REPLACE_EXISTING);
            }
            String previous = driver.getQrCodeUrl();
            String url = "/uploads/" + filename;
            driver.setQrCodeUrl(url);
            deleteQuietly(dir, previous);   // otherwise every re-upload leaks a file
            return url;
        } catch (IOException e) {
            throw new IllegalStateException("Could not store the QR code image", e);
        }
    }

    @Transactional
    public Driver updateProfile(String driverId, String name, int capacity, String vehicleNumber) {
        if (!(capacity == 4 || capacity == 5 || capacity == 7)) {
            throw new BadRequestException("Capacity must be 4, 5 or 7");
        }
        Driver driver = get(driverId);

        // The auto carries its own copy of capacity, which the matcher uses for
        // every seat decision. Leaving it stale would let a driver who switched
        // to a smaller vehicle keep being sold the old number of seats.
        Auto auto = autos.findByIdForUpdate(autoFor(driverId).getId())
                .orElseThrow(() -> new NotFoundException("No auto registered for this driver"));
        if (capacity < auto.getSeatsBooked()) {
            throw new ConflictException(
                    "Cannot reduce capacity to " + capacity + " while " + auto.getSeatsBooked()
                            + " seat(s) are booked; complete the trip first");
        }
        auto.changeCapacity(capacity);

        driver.updateProfile(name, capacity, vehicleNumber);
        return driver;
    }

    /** Best-effort cleanup of a superseded upload; never fails the request. */
    private void deleteQuietly(Path dir, String publicUrl) {
        if (publicUrl == null || publicUrl.isBlank()) return;
        try {
            String name = publicUrl.substring(publicUrl.lastIndexOf('/') + 1);
            Path target = dir.resolve(name).normalize();
            if (target.startsWith(dir)) Files.deleteIfExists(target);
        } catch (Exception e) {
            log.warn("Could not remove superseded QR image {}: {}", publicUrl, e.getMessage());
        }
    }

    /** Returns the media type implied by the file's magic bytes, or null. */
    private String sniffImageType(MultipartFile file) {
        try {
            byte[] head = new byte[12];
            try (var in = file.getInputStream()) {
                if (in.readNBytes(head, 0, 12) < 12) return null;
            }
            if ((head[0] & 0xFF) == 0x89 && head[1] == 'P' && head[2] == 'N' && head[3] == 'G') {
                return "image/png";
            }
            if ((head[0] & 0xFF) == 0xFF && (head[1] & 0xFF) == 0xD8 && (head[2] & 0xFF) == 0xFF) {
                return "image/jpeg";
            }
            if (head[0] == 'R' && head[1] == 'I' && head[2] == 'F' && head[3] == 'F'
                    && head[8] == 'W' && head[9] == 'E' && head[10] == 'B' && head[11] == 'P') {
                return "image/webp";
            }
            return null;
        } catch (IOException e) {
            return null;
        }
    }
}
