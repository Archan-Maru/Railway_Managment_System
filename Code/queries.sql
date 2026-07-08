1. Find Direct Trains
Description: Searches for direct trains between a source and destination city. It uses a self-join on the schedule table and specifically checks stop_sequence to ensure the train visits the source city before the destination city.

sql

SELECT 
    t.train_no,
    t.name AS train_name,
    src_rs.name AS departure_station,
    src_sch.dep_time AS departure_time,
    dest_rs.name AS arrival_station,
    dest_sch.arr_time AS arrival_time
FROM schedule src_sch
JOIN schedule dest_sch ON src_sch.train_no = dest_sch.train_no
JOIN train t ON src_sch.train_no = t.train_no
JOIN railway_station src_rs ON src_sch.curr_station_id = src_rs.station_id
JOIN railway_station dest_rs ON dest_sch.curr_station_id = dest_rs.station_id
WHERE src_rs.city = 'Mumbai' 
  AND dest_rs.city = 'New Delhi'
  AND src_sch.stop_sequence < dest_sch.stop_sequence;



2. Check Segment-Wise Seat Availability
Description: Calculates the exact number of available seats per class for a specific date and train. It uses a subquery to look up the specific route legs the user intends to travel, ensuring seats that are occupied on non-overlapping segments remain available.

sql

SELECT 
    s.seat_type,
    COUNT(s.seat_id) AS total_capacity,
    SUM(CASE WHEN occupied_legs.seat_id IS NULL THEN 1 ELSE 0 END) AS available_seats
FROM seat s
LEFT JOIN (
    SELECT DISTINCT seat_id 
    FROM seat_reservation_ledger
    WHERE journey_date = '2026-07-15' 
      AND sch_id IN (
        SELECT sch_id
        FROM schedule
        WHERE train_no = 101
          AND stop_sequence >= 1
          AND stop_sequence < 3
      )
) occupied_legs 
    ON s.seat_id = occupied_legs.seat_id
WHERE s.train_no = 101
GROUP BY s.seat_type;



3. Find Connecting (Indirect) Trains
Description: Identifies routes between two cities that require exactly one transfer. It uses Common Table Expressions (CTEs) to find all departures from the source and arrivals at the destination, joining them on a shared transit station. It also includes buffer time logic for realistic layovers.

sql

WITH Leg1 AS (
    SELECT 
        src.train_no AS t1_no,
        src.dep_time AS t1_depart,
        dest.curr_station_id AS transit_station,
        dest.arr_time AS t1_arrive
    FROM schedule src
    JOIN schedule dest ON src.train_no = dest.train_no
    WHERE src.curr_station_id = (SELECT station_id FROM railway_station WHERE city = 'Pune')
      AND src.stop_sequence < dest.stop_sequence
),
Leg2 AS (
    SELECT 
        src.train_no AS t2_no,
        src.curr_station_id AS transit_station,
        src.dep_time AS t2_depart,
        dest.arr_time AS t2_arrive
    FROM schedule src
    JOIN schedule dest ON src.train_no = dest.train_no
    WHERE dest.curr_station_id = (SELECT station_id FROM railway_station WHERE city = 'Delhi')
      AND src.stop_sequence < dest.stop_sequence
)
SELECT 
    t1.name AS first_train,
    rs_transit.name AS transit_station,
    t2.name AS second_train,
    l1.t1_arrive AS arrive_at_transit,
    l2.t2_depart AS depart_from_transit,
    (l2.t2_depart - l1.t1_arrive) AS layover_duration
FROM Leg1 l1
JOIN Leg2 l2 ON l1.transit_station = l2.transit_station
JOIN train t1 ON l1.t1_no = t1.train_no
JOIN train t2 ON l2.t2_no = t2.train_no
JOIN railway_station rs_transit ON l1.transit_station = rs_transit.station_id
WHERE l2.t2_depart >= l1.t1_arrive + INTERVAL '30 minutes'
  AND l2.t2_depart <= l1.t1_arrive + INTERVAL '12 hours';




4. Generate Passenger Manifest (Coach Chart)
Description: Compiles a tabular list of all passengers traveling on a specific train on a given date. Handles both Confirmed and Waitlisted passengers by utilizing a LEFT JOIN on the physical seats table, replacing NULL seats with 'WL'.

sql

SELECT 
    b.pnr AS "PNR",
    u.username AS "Booked By",
    p.name AS "Passenger Name",
    p.age AS "Age",
    src_rs.name AS "Boarding At",
    dest_rs.name AS "Deboarding At",
    COALESCE(s.seat_no::VARCHAR, 'WL') AS "Seat No",
    bp.seat_type AS "Class",
    bp.status AS "Ticket Status"
FROM booking b
JOIN users u ON b.user_id = u.user_id
JOIN booking_passenger bp ON b.pnr = bp.pnr
JOIN passenger p ON bp.pid = p.pid
LEFT JOIN seat s ON bp.seat_id = s.seat_id
JOIN railway_station src_rs ON b.src_station_id = src_rs.station_id
JOIN railway_station dest_rs ON b.dest_station_id = dest_rs.station_id
WHERE b.train_no = 101 
  AND b.journey_date = '2026-07-15'
  AND bp.status IN ('Confirmed', 'Waiting')
ORDER BY 
    bp.seat_type ASC,
    s.seat_no ASC NULLS LAST;




5. Waitlist Upgrade Queue Process
Description: When a confirmed seat is vacated on a specific leg, this query identifies the passenger who has been waitlisted the longest for a matching segment and class. It limits the result to 1 to grab the exact next passenger in line for an automatic upgrade.

sql

WITH PassengerLegs AS (
    SELECT 
        bp.reservation_id,
        b.pnr,
        p.name AS passenger_name,
        b.booking_time,
        bp.seat_type,
        bp.status,
        src_sch.stop_sequence AS boarding_seq,
        dest_sch.stop_sequence AS deboarding_seq
    FROM booking_passenger bp
    JOIN booking b ON bp.pnr = b.pnr
    JOIN passenger p ON bp.pid = p.pid
    JOIN schedule src_sch ON b.train_no = src_sch.train_no 
                         AND b.src_station_id = src_sch.curr_station_id
    JOIN schedule dest_sch ON b.train_no = dest_sch.train_no 
                          AND b.dest_station_id = dest_sch.curr_station_id
    WHERE b.train_no = 101 
      AND b.journey_date = '2026-07-15'
      AND bp.seat_type = 'AC_1_Tier'
      AND bp.status = 'Waiting'
)
SELECT 
    reservation_id,
    pnr,
    passenger_name,
    booking_time,
    seat_type,
    status
FROM PassengerLegs
WHERE boarding_seq >= 1 
  AND deboarding_seq <= 2
ORDER BY 
    booking_time ASC,
    reservation_id ASC
LIMIT 1;




6. Dynamic Journey Fare Calculation
Description: Calculates the exact, dynamic ticket price for a passenger's requested journey. It uses a CTE to establish the sequence bounds of the trip, then joins back to the schedule to sum the incremental segment fares that fall within those bounds.

sql

WITH JourneyBounds AS (
    SELECT 
        src_sch.train_no,
        src_sch.stop_sequence AS start_seq,
        dest_sch.stop_sequence AS end_seq
    FROM schedule src_sch
    JOIN schedule dest_sch ON src_sch.train_no = dest_sch.train_no
    JOIN railway_station src_rs ON src_sch.curr_station_id = src_rs.station_id
    JOIN railway_station dest_rs ON dest_sch.curr_station_id = dest_rs.station_id
    WHERE src_rs.city = 'Surat' 
      AND dest_rs.city = 'Delhi'
      AND src_sch.train_no = 101
)
SELECT 
    t.name AS train_name,
    'Surat' AS "From",
    'Delhi' AS "To",
    SUM(sch.fare) AS total_ticket_price
FROM JourneyBounds jb
JOIN schedule sch ON jb.train_no = sch.train_no
JOIN train t ON jb.train_no = t.train_no
WHERE sch.stop_sequence >= jb.start_seq 
  AND sch.stop_sequence < jb.end_seq
GROUP BY t.name, jb.start_seq, jb.end_seq;