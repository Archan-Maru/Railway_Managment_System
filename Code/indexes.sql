
CREATE INDEX IF NOT EXISTS idx_booking_journey_date ON booking(journey_date);
CREATE INDEX IF NOT EXISTS idx_ledger_journey_date ON seat_reservation_ledger(journey_date);

CREATE INDEX IF NOT EXISTS idx_booking_passenger_pnr ON booking_passenger(pnr);
