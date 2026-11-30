package com.thapar.auto.demo;

import com.thapar.auto.domain.Auto;
import com.thapar.auto.domain.Driver;
import com.thapar.auto.domain.PrincipalType;
import com.thapar.auto.domain.Student;
import com.thapar.auto.exception.BadRequestException;
import com.thapar.auto.exception.NotFoundException;
import com.thapar.auto.repository.AutoRepository;
import com.thapar.auto.repository.DriverRepository;
import com.thapar.auto.repository.StudentRepository;
import com.thapar.auto.service.SessionService;
import com.thapar.auto.web.dto.Responses;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.util.Comparator;
import java.util.List;
import java.util.Map;

/**
 * Password-free sign-in for demos.
 *
 * Exists only while app.demo-mode is true; with it off this controller is not
 * created at all, so these routes return 404 rather than relying on a check
 * that could be forgotten. It still issues ordinary session tokens, so every
 * other route keeps its normal role checks -- only the password step is skipped.
 */
@RestController
@RequestMapping("/api/demo")
@ConditionalOnProperty(prefix = "app", name = "demo-mode", havingValue = "true")
public class DemoController {

    private final StudentRepository students;
    private final DriverRepository drivers;
    private final AutoRepository autos;
    private final SessionService sessions;

    public DemoController(StudentRepository students, DriverRepository drivers,
                          AutoRepository autos, SessionService sessions) {
        this.students = students;
        this.drivers = drivers;
        this.autos = autos;
        this.sessions = sessions;
    }

    public record DemoAccount(String role, String id, String name, String detail) { }
    public record DemoLogin(String role, String id) { }

    @GetMapping("/accounts")
    @Transactional(readOnly = true)
    public Map<String, List<DemoAccount>> accounts() {
        List<DemoAccount> studentList = students.findAll().stream()
                .sorted(Comparator.comparing(Student::getName))
                .map(s -> new DemoAccount("student", s.getId(), s.getName(), s.getEmail()))
                .toList();
        List<DemoAccount> driverList = drivers.findAll().stream()
                .sorted(Comparator.comparing(Driver::getName))
                .map(d -> new DemoAccount("driver", d.getId(), d.getName(),
                        d.getCapacity() + "-seater · " + (d.getVehicleNumber() == null ? d.getPhone() : d.getVehicleNumber())))
                .toList();
        return Map.of("students", studentList, "drivers", driverList);
    }

    @PostMapping("/login")
    @Transactional
    public Object login(@RequestBody DemoLogin body) {
        if (body == null || body.role() == null || body.id() == null) {
            throw new BadRequestException("role and id are required");
        }
        if ("student".equals(body.role())) {
            Student s = students.findById(body.id())
                    .orElseThrow(() -> new NotFoundException("No such demo student"));
            return new Responses.SessionView(s.getId(), s.getName(), s.getEmail(),
                    sessions.issue(s.getId(), PrincipalType.STUDENT));
        }
        if ("driver".equals(body.role())) {
            Driver d = drivers.findById(body.id())
                    .orElseThrow(() -> new NotFoundException("No such demo driver"));
            String autoId = autos.findByDriverId(d.getId()).map(Auto::getId)
                    .orElseGet(() -> autos.save(new Auto(d)).getId());
            return new Responses.DriverSessionView(d.getId(), d.getName(), d.getPhone(), autoId,
                    d.getVehicleNumber(), d.getQrCodeUrl(),
                    sessions.issue(d.getId(), PrincipalType.DRIVER), false);
        }
        throw new BadRequestException("role must be student or driver");
    }
}
