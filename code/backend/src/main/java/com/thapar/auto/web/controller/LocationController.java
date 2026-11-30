package com.thapar.auto.web.controller;

import com.thapar.auto.repository.LocationRepository;
import com.thapar.auto.web.dto.Responses;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/api")
public class LocationController {

    private final LocationRepository locations;

    public LocationController(LocationRepository locations) {
        this.locations = locations;
    }

    /** Public: the stop catalogue carries no personal data and the app needs it before sign-in. */
    @GetMapping("/locations")
    public List<Responses.LocationView> all() {
        return locations.findAllByOrderByStopOrderAsc().stream()
                .map(Responses.LocationView::of)
                .toList();
    }

    @GetMapping("/health")
    public java.util.Map<String, String> health() {
        return java.util.Map.of("status", "UP");
    }
}
