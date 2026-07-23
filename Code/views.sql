
CREATE OR REPLACE VIEW coach_chart AS
SELECT
    b.pnr AS pnr,
    b.train_no,
    b.journey_date,
    u.username AS booked_by,
    p.name AS passenger_name,
    p.age AS age,
    src_rs.name AS boarding_at,
    dest_rs.name AS deboarding_at,
    COALESCE(s.seat_no::VARCHAR, 'WL') AS seat_no,
    bp.seat_type AS class,
    bp.status AS ticket_status
FROM booking b
JOIN users u ON b.user_id = u.user_id
JOIN booking_passenger bp ON b.pnr = bp.pnr
JOIN passenger p ON bp.pid = p.pid
LEFT JOIN seat s ON bp.seat_id = s.seat_id
JOIN railway_station src_rs ON b.src_station_id = src_rs.station_id
JOIN railway_station dest_rs ON b.dest_station_id = dest_rs.station_id
WHERE bp.status IN ('Confirmed', 'Waiting');
