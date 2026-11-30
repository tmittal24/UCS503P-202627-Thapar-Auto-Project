package com.thapar.auto.domain;

import jakarta.persistence.*;

@Entity
@Table(name = "locations")
public class Location {

    @Id
    @Column(length = 36)
    private String id;

    @Column(nullable = false, length = 120)
    private String name;

    /** Ordinal position along the campus route; the sole geometry the matcher uses. */
    @Column(name = "stop_order", nullable = false)
    private int stopOrder;

    protected Location() { }

    public Location(String id, String name, int stopOrder) {
        this.id = id;
        this.name = name;
        this.stopOrder = stopOrder;
    }

    public String getId() { return id; }
    public String getName() { return name; }
    public int getStopOrder() { return stopOrder; }
}
