
CREATE OR REPLACE FUNCTION promote_next_waitlisted()
RETURNS TRIGGER AS $$
DECLARE
    v_train_no INT;
    v_journey_date DATE;
    v_freed_start_seq INT;
    v_freed_end_seq INT;
    v_candidate_reservation_id INT;
    v_candidate_pnr UUID;
    v_candidate_start_seq INT;
    v_candidate_end_seq INT;
BEGIN
    IF OLD.status = 'Cancelled' OR NEW.status <> 'Cancelled' OR OLD.seat_id IS NULL THEN
        RETURN NEW;
    END IF;

    SELECT b.train_no, b.journey_date,
           src_sch.stop_sequence, dest_sch.stop_sequence
    INTO v_train_no, v_journey_date, v_freed_start_seq, v_freed_end_seq
    FROM booking b
    JOIN schedule src_sch ON b.train_no = src_sch.train_no AND b.src_station_id = src_sch.curr_station_id
    JOIN schedule dest_sch ON b.train_no = dest_sch.train_no AND b.dest_station_id = dest_sch.curr_station_id
    WHERE b.pnr = OLD.pnr;

    DELETE FROM seat_reservation_ledger
    WHERE seat_id = OLD.seat_id
      AND journey_date = v_journey_date
      AND pnr = OLD.pnr;

    SELECT bp2.reservation_id, bp2.pnr, src_sch2.stop_sequence, dest_sch2.stop_sequence
    INTO v_candidate_reservation_id, v_candidate_pnr, v_candidate_start_seq, v_candidate_end_seq
    FROM booking_passenger bp2
    JOIN booking b2 ON bp2.pnr = b2.pnr
    JOIN schedule src_sch2 ON b2.train_no = src_sch2.train_no AND b2.src_station_id = src_sch2.curr_station_id
    JOIN schedule dest_sch2 ON b2.train_no = dest_sch2.train_no AND b2.dest_station_id = dest_sch2.curr_station_id
    WHERE b2.train_no = v_train_no
      AND b2.journey_date = v_journey_date
      AND bp2.seat_type = OLD.seat_type
      AND bp2.status = 'Waiting'
      AND src_sch2.stop_sequence >= v_freed_start_seq
      AND dest_sch2.stop_sequence <= v_freed_end_seq
    ORDER BY b2.booking_time ASC, bp2.reservation_id ASC
    LIMIT 1;

    IF v_candidate_reservation_id IS NOT NULL THEN
        UPDATE booking_passenger
        SET seat_id = OLD.seat_id, status = 'Confirmed'
        WHERE reservation_id = v_candidate_reservation_id;

        INSERT INTO seat_reservation_ledger (seat_id, journey_date, pnr, sch_id)
        SELECT OLD.seat_id, v_journey_date, v_candidate_pnr, sch.sch_id
        FROM schedule sch
        WHERE sch.train_no = v_train_no
          AND sch.stop_sequence >= v_candidate_start_seq
          AND sch.stop_sequence < v_candidate_end_seq
        ON CONFLICT (seat_id, journey_date, sch_id) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_promote_on_cancel
AFTER UPDATE OF status ON booking_passenger
FOR EACH ROW
EXECUTE FUNCTION promote_next_waitlisted();
