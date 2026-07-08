CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TYPE SEAT_TYPE AS ENUM ('Sleeper', 'AC_3_Tier', 'AC_2_Tier', 'AC_1_Tier', 'General');
CREATE TYPE BOOKING_STATUS AS ENUM ('Confirmed', 'Waiting', 'Cancelled');
CREATE TYPE DAY_OF_WEEK AS ENUM ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday');

CREATE TABLE IF NOT EXISTS railway_station (
    station_id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    city VARCHAR(100) NOT NULL,
    state VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS train (
    train_no SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    src_station_id INT NOT NULL,
    dest_station_id INT NOT NULL,
    total_seats INT NOT NULL CHECK(total_seats >= 0),
    FOREIGN KEY(src_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE,
    FOREIGN KEY(dest_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS train_running_days (
    train_no INT NOT NULL,
    day_name DAY_OF_WEEK NOT NULL,
    PRIMARY KEY (train_no, day_name),
    FOREIGN KEY(train_no) REFERENCES train(train_no) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS users (
    user_id SERIAL PRIMARY KEY,
    username VARCHAR(100) NOT NULL,
    email_id VARCHAR(100) NOT NULL UNIQUE CHECK(
        email_id ~* '^[A-Za-z0-9._%-]+@[A-Za-z0-9.-]+[.][A-Za-z]+$'
    ),
    age INT NOT NULL CHECK(age > 0),
    mobile_no VARCHAR(20) NOT NULL
);

CREATE TABLE IF NOT EXISTS passenger (
    pid UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    age INT NOT NULL CHECK (age > 0)
);

CREATE TABLE IF NOT EXISTS seat (
    seat_id SERIAL PRIMARY KEY,
    seat_no INT CHECK(seat_no > 0),
    train_no INT NOT NULL,
    seat_type SEAT_TYPE NOT NULL,
    UNIQUE(seat_no, train_no),
    FOREIGN KEY(train_no) REFERENCES train(train_no) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS schedule (
    sch_id SERIAL PRIMARY KEY,
    train_no INT NOT NULL,
    stop_sequence INT NOT NULL CHECK(stop_sequence > 0),
    curr_station_id INT NOT NULL,
    next_station_id INT,
    arr_day_offset INT NOT NULL CHECK(arr_day_offset >= 0),
    arr_time TIME NOT NULL,
    dep_day_offset INT NOT NULL CHECK(dep_day_offset >= 0),
    dep_time TIME NOT NULL,
    fare NUMERIC(7, 2) NOT NULL CHECK(fare >= 0),
    delay_time INTERVAL NOT NULL CHECK(delay_time >= INTERVAL '0'),
    UNIQUE(train_no, stop_sequence),
    UNIQUE(train_no, curr_station_id),
    FOREIGN KEY(train_no) REFERENCES train(train_no) ON DELETE CASCADE,
    FOREIGN KEY(curr_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE,
    FOREIGN KEY(next_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS booking (
    pnr UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id INT NOT NULL,
    train_no INT NOT NULL,
    src_station_id INT NOT NULL,
    dest_station_id INT NOT NULL,
    journey_date DATE NOT NULL CHECK(journey_date - CURRENT_DATE >= 0),
    total_cost NUMERIC(9, 2) NOT NULL CHECK (total_cost > 0),
    booking_status BOOKING_STATUS DEFAULT 'Waiting',
    booking_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    FOREIGN KEY(train_no) REFERENCES train(train_no) ON DELETE CASCADE,
    FOREIGN KEY(src_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE,
    FOREIGN KEY(dest_station_id) REFERENCES railway_station(station_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS booking_passenger (
    reservation_id SERIAL PRIMARY KEY,
    pnr UUID NOT NULL,
    pid UUID NOT NULL,
    seat_id INT,
    seat_type SEAT_TYPE NOT NULL,
    status BOOKING_STATUS DEFAULT 'Waiting',
    fare NUMERIC(7, 2) NOT NULL CHECK(fare >= 0),
    UNIQUE(pnr, pid),
    FOREIGN KEY(pnr) REFERENCES booking(pnr) ON DELETE CASCADE,
    FOREIGN KEY(pid) REFERENCES passenger(pid) ON DELETE CASCADE,
    FOREIGN KEY(seat_id) REFERENCES seat(seat_id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS seat_reservation_ledger (
    ledger_id SERIAL PRIMARY KEY,
    seat_id INT NOT NULL,
    journey_date DATE NOT NULL,
    pnr UUID NOT NULL,
    sch_id INT NOT NULL,
    UNIQUE(seat_id, journey_date, sch_id),
    FOREIGN KEY(seat_id) REFERENCES seat(seat_id) ON DELETE CASCADE,
    FOREIGN KEY(pnr) REFERENCES booking(pnr) ON DELETE CASCADE,
    FOREIGN KEY(sch_id) REFERENCES schedule(sch_id) ON DELETE CASCADE
);