package com.example.mthub.reservation.dto;

import com.example.mthub.reservation.entity.PaymentStatus;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import lombok.Getter;

import java.time.LocalDate;

@Getter
public class ReservationResponse {

    private final Long reservationId;
    private final Long guestId;
    private final Long optionId;
    private final String optionName;
    private final Integer price;
    private final LocalDate startDate;
    private final LocalDate endDate;
    private final Integer headcount;
    private final ReservationStatus reservationStatus;
    private final PaymentStatus paymentStatus;

    public ReservationResponse(Reservation reservation) {
        this.reservationId = reservation.getReservationId();
        this.guestId = reservation.getGuest().getUserId();
        this.optionId = reservation.getServiceOption().getOptionId();
        this.optionName = reservation.getServiceOption().getName();
        this.price = reservation.getServiceOption().getPrice();
        this.startDate = reservation.getStartDate();
        this.endDate = reservation.getEndDate();
        this.headcount = reservation.getHeadcount();
        this.reservationStatus = reservation.getReservationStatus();
        this.paymentStatus = reservation.getPaymentStatus();
    }
}
