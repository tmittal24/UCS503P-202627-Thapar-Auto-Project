package com.thapar.auto.domain;

import jakarta.persistence.MappedSuperclass;
import jakarta.persistence.PostLoad;
import jakarta.persistence.PostPersist;
import jakarta.persistence.Transient;
import org.springframework.data.domain.Persistable;

/**
 * Base for entities that assign their own identifier.
 *
 * Without this, Spring Data sees a non-null id, concludes the entity already
 * exists and calls merge() instead of persist(). That costs a needless SELECT
 * before every insert and -- more subtly -- returns a *different* managed
 * instance, silently discarding any @Transient state the caller had set.
 */
@MappedSuperclass
public abstract class BaseEntity implements Persistable<String> {

    @Transient
    private boolean isNew = true;

    @Override
    public boolean isNew() { return isNew; }

    @PostLoad
    @PostPersist
    void markPersisted() { this.isNew = false; }
}
