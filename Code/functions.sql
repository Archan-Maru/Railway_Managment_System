
CREATE OR REPLACE FUNCTION calculate_fare(
    p_train_no INT,
    p_src_city VARCHAR,
    p_dest_city VARCHAR
) RETURNS NUMERIC AS $$
DECLARE
    v_total_fare NUMERIC;
BEGIN
    WITH JourneyBounds AS (
        SELECT
            src_sch.train_no,
            src_sch.stop_sequence AS start_seq,
            dest_sch.stop_sequence AS end_seq
        FROM schedule src_sch
        JOIN schedule dest_sch ON src_sch.train_no = dest_sch.train_no
        JOIN railway_station src_rs ON src_sch.curr_station_id = src_rs.station_id
        JOIN railway_station dest_rs ON dest_sch.curr_station_id = dest_rs.station_id
        WHERE src_rs.city = p_src_city
          AND dest_rs.city = p_dest_city
          AND src_sch.train_no = p_train_no
    )
    SELECT SUM(sch.fare) INTO v_total_fare
    FROM JourneyBounds jb
    JOIN schedule sch ON jb.train_no = sch.train_no
    WHERE sch.stop_sequence >= jb.start_seq
      AND sch.stop_sequence < jb.end_seq;

    RETURN COALESCE(v_total_fare, 0);
END;
$$ LANGUAGE plpgsql;
