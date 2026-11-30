package com.thapar.auto.repository;

import com.thapar.auto.domain.Student;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Optional;

public interface StudentRepository extends JpaRepository<Student, String> {
    /** Emails are persisted lower-cased, so this lookup is case-insensitive by construction. */
    Optional<Student> findByEmail(String email);
}
