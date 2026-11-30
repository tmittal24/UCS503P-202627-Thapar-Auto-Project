package com.thapar.auto.domain;

/**
 * Full booking lifecycle. The prototype tracked only PENDING/PAID, which left
 * finished rides indistinguishable from active ones; COMPLETED and CANCELLED
 * close that gap.
 */
/** ONBOARD: the driver has verified the rider's OTP and the ride is under way. */
public enum BookingStatus { PENDING, PAID, ONBOARD, COMPLETED, CANCELLED }
