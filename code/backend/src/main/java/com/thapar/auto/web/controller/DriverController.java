package com.thapar.auto.web.controller;

import com.thapar.auto.domain.Auto;
import com.thapar.auto.security.CurrentUser;
import com.thapar.auto.service.DriverService;
import com.thapar.auto.service.MatchingService;
import com.thapar.auto.web.dto.Requests;
import com.thapar.auto.web.dto.Responses;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;
import java.util.Map;

/**
 * Driver-side operations. Every route here acts on the *signed-in* driver's own
 * auto, resolved from the session, so none of them takes an auto id that a
 * caller could point at somebody else's vehicle.
 */
@RestController
@RequestMapping("/api")
public class DriverController {

    private final DriverService drivers;
    private final MatchingService matching;
    private final CurrentUser currentUser;

    public DriverController(DriverService drivers, MatchingService matching, CurrentUser currentUser) {
        this.drivers = drivers;
        this.matching = matching;
        this.currentUser = currentUser;
    }

    private Responses.DriverView view(com.thapar.auto.domain.Driver d) {
        return Responses.DriverView.of(d, drivers.ratingOf(d.getId()));
    }

    @GetMapping("/drivers/me")
    public Responses.DriverView me() {
        return view(drivers.get(currentUser.requireDriverId()));
    }

    /** Today's and lifetime earnings, rides and rating, like a Rapido Captain card. */
    @GetMapping("/drivers/me/earnings")
    public Responses.EarningsView earnings() {
        return Responses.EarningsView.of(drivers.earningsOf(currentUser.requireDriverId()));
    }

    /** Starts a passenger's ride once the driver enters the OTP the rider shows them. */
    @PostMapping("/autos/mine/bookings/{bookingId}/board")
    public Responses.ManifestEntry board(@PathVariable String bookingId,
                                         @Valid @RequestBody Requests.BoardPassenger body) {
        return Responses.ManifestEntry.of(
                drivers.boardPassenger(currentUser.requireDriverId(), bookingId, body.otp()));
    }

    @PatchMapping("/drivers/me")
    public Responses.DriverView updateProfile(@Valid @RequestBody Requests.UpdateDriverProfile body) {
        return view(drivers.updateProfile(
                currentUser.requireDriverId(), body.name(), body.capacity(), body.vehicleNumber()));
    }

    @PostMapping(value = "/drivers/me/qr", consumes = "multipart/form-data")
    public Map<String, String> uploadQr(@RequestPart("qrCode") MultipartFile file) {
        return Map.of("qrCodeUrl", drivers.storeQrCode(currentUser.requireDriverId(), file));
    }

    @GetMapping("/autos/mine")
    public Responses.AutoView myAuto() {
        return Responses.AutoView.of(drivers.autoFor(currentUser.requireDriverId()));
    }

    /** Go online (join the queue) or offline (stop getting rides). */
    @PostMapping("/autos/mine/online")
    public Responses.AutoView setOnline(@RequestBody Requests.SetOnline body) {
        return Responses.AutoView.of(drivers.setOnline(currentUser.requireDriverId(), body.online()));
    }

    /** Passenger manifest for the driver's own auto: names only, no email addresses. */
    @GetMapping("/autos/mine/manifest")
    public List<Responses.ManifestEntry> manifest() {
        return drivers.manifestFor(currentUser.requireDriverId()).stream()
                .map(Responses.ManifestEntry::of)
                .toList();
    }

    @GetMapping("/autos/mine/queue-position")
    public Responses.QueuePositionView queuePosition() {
        Auto auto = drivers.autoFor(currentUser.requireDriverId());
        return new Responses.QueuePositionView(matching.queuePosition(auto.getId()).orElse(null));
    }

    /** Closes the trip: completes every live booking and requeues the auto. */
    @PostMapping("/autos/mine/complete-trip")
    public Responses.AutoView completeTrip() {
        Auto auto = drivers.autoFor(currentUser.requireDriverId());
        return Responses.AutoView.of(matching.completeTrip(auto.getId()));
    }

    /**
     * Driver details for the payment screen. Any signed-in user may read this,
     * because a passenger needs the name, vehicle and UPI QR of the driver they
     * have been assigned.
     */
    @GetMapping("/drivers/{id}")
    public Responses.DriverView byId(@PathVariable String id) {
        currentUser.require();
        return view(drivers.get(id));
    }
}
