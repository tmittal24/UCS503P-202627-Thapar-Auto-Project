package com.thapar.auto.repository;

import com.thapar.auto.domain.Location;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface LocationRepository extends JpaRepository<Location, String> {
    List<Location> findAllByOrderByStopOrderAsc();
}
