-- =============================================================
-- US Flight Delays · 01_schema.sql (PostgreSQL)
-- Crea el esquema "flights" con las tablas de staging y el modelo estrella.
-- Antes, una sola vez: crea la base flight_delays y conéctate a ella.
-- Se puede correr varias veces: borra y recrea todo.
-- =============================================================

DROP SCHEMA IF EXISTS flights CASCADE;   -- CASCADE borra también todo lo que hay adentro
CREATE SCHEMA flights;
SET search_path TO flights;              -- lo que sigue se crea dentro de "flights"

-- -------------------------------------------------------------
-- 1. STAGING: los CSV tal cual, todo como texto.
--    Las columnas van en el mismo orden del CSV (COPY llena por posición).
-- -------------------------------------------------------------
CREATE TABLE stg_ontime (
    year                  VARCHAR(4),
    month                 VARCHAR(2),
    day_of_month          VARCHAR(2),
    day_of_week           VARCHAR(1),    -- 1 = lunes … 7 = domingo
    fl_date               VARCHAR(25),   -- "7/1/2026 12:00:00 AM"
    op_unique_carrier     VARCHAR(3),
    tail_num              VARCHAR(10),
    op_carrier_fl_num     VARCHAR(6),
    origin_airport_id     VARCHAR(6),
    origin_airport_seq_id VARCHAR(8),
    origin_city_market_id VARCHAR(6),
    origin                VARCHAR(3),
    origin_city_name      VARCHAR(60),
    origin_state_abr      VARCHAR(2),
    dest_airport_id       VARCHAR(6),
    dest_airport_seq_id   VARCHAR(8),
    dest_city_market_id   VARCHAR(6),
    dest                  VARCHAR(3),
    dest_city_name        VARCHAR(60),
    dest_state_abr        VARCHAR(2),
    crs_dep_time          VARCHAR(4),    -- hhmm, hora local
    dep_time              VARCHAR(4),
    dep_delay             VARCHAR(10),   -- "27.00"
    dep_del15             VARCHAR(5),
    crs_arr_time          VARCHAR(4),
    arr_time              VARCHAR(4),
    arr_delay             VARCHAR(10),
    arr_del15             VARCHAR(5),
    cancelled             VARCHAR(5),
    cancellation_code     VARCHAR(1),
    diverted              VARCHAR(5),
    air_time              VARCHAR(10),
    distance              VARCHAR(10),
    carrier_delay         VARCHAR(10),
    weather_delay         VARCHAR(10),
    nas_delay             VARCHAR(10),
    security_delay        VARCHAR(10),
    late_aircraft_delay   VARCHAR(10)
);

-- Lookups de BTS: solo Code y Description
CREATE TABLE stg_carriers     (code VARCHAR(10), description VARCHAR(150));
CREATE TABLE stg_airports     (code VARCHAR(10), description VARCHAR(150));
CREATE TABLE stg_cancellation (code VARCHAR(10), description VARCHAR(150));

-- -------------------------------------------------------------
-- 2. DIMENSIONES
--    Postgres no tiene TINYINT: el entero más pequeño es SMALLINT.
-- -------------------------------------------------------------
CREATE TABLE dim_date (
    date_key     DATE PRIMARY KEY,
    year         SMALLINT    NOT NULL,
    month        SMALLINT    NOT NULL,
    month_name   VARCHAR(10) NOT NULL,
    day_of_month SMALLINT    NOT NULL,
    day_of_week  SMALLINT    NOT NULL,   -- 1 = lunes … 7 = domingo
    day_name     VARCHAR(10) NOT NULL,
    is_weekend   BOOLEAN     NOT NULL
);

CREATE TABLE dim_carrier (
    carrier_code VARCHAR(3)   PRIMARY KEY,
    carrier_name VARCHAR(100) NOT NULL
);

CREATE TABLE dim_airport (
    airport_id   INT          PRIMARY KEY,   -- ID de BTS
    iata_code    VARCHAR(3)   NOT NULL,      -- "LAX"
    airport_name VARCHAR(120),
    city_name    VARCHAR(60)  NOT NULL,
    state_abr    VARCHAR(2)   NOT NULL
);

CREATE TABLE dim_cancellation (
    cancellation_code VARCHAR(1)   PRIMARY KEY,
    reason            VARCHAR(100) NOT NULL
);

-- -------------------------------------------------------------
-- 3. HECHOS: una fila = un vuelo programado
-- -------------------------------------------------------------
CREATE TABLE fact_flights (
    -- IDENTITY = el AUTO_INCREMENT de Postgres (versión estándar de SQL)
    flight_id           INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    -- Llaves hacia las dimensiones
    flight_date         DATE       NOT NULL,
    carrier_code        VARCHAR(3) NOT NULL,
    origin_airport_id   INT        NOT NULL,
    dest_airport_id     INT        NOT NULL,
    cancellation_code   VARCHAR(1),            -- NULL si no se canceló

    -- Datos del vuelo (horas en hhmm local, retrasos en minutos)
    flight_number       SMALLINT NOT NULL,
    tail_num            VARCHAR(10),
    crs_dep_time        SMALLINT,              -- salida programada
    dep_hour            SMALLINT,              -- calculada al cargar (0–23)
    dep_time            SMALLINT,
    dep_delay           SMALLINT,              -- negativo = salió antes
    dep_del15           BOOLEAN,               -- true = retraso de 15 min o más
    crs_arr_time        SMALLINT,
    arr_time            SMALLINT,
    arr_delay           SMALLINT,
    arr_del15           BOOLEAN,
    cancelled           BOOLEAN NOT NULL,
    diverted            BOOLEAN NOT NULL,
    air_time            SMALLINT,
    distance            SMALLINT,              -- millas

    -- Causas del retraso (solo llenas si arr_delay >= 15)
    carrier_delay       SMALLINT,
    weather_delay       SMALLINT,
    nas_delay           SMALLINT,              -- sistema aéreo nacional
    security_delay      SMALLINT,
    late_aircraft_delay SMALLINT,              -- el avión venía tarde

    CONSTRAINT fk_date    FOREIGN KEY (flight_date)       REFERENCES dim_date (date_key),
    CONSTRAINT fk_carrier FOREIGN KEY (carrier_code)      REFERENCES dim_carrier (carrier_code),
    CONSTRAINT fk_origin  FOREIGN KEY (origin_airport_id) REFERENCES dim_airport (airport_id),
    CONSTRAINT fk_dest    FOREIGN KEY (dest_airport_id)   REFERENCES dim_airport (airport_id),
    CONSTRAINT fk_canc    FOREIGN KEY (cancellation_code) REFERENCES dim_cancellation (cancellation_code)
);

-- En Postgres los índices se crean aparte, no dentro del CREATE TABLE
CREATE INDEX ix_route        ON fact_flights (origin_airport_id, dest_airport_id);
CREATE INDEX ix_carrier_date ON fact_flights (carrier_code, flight_date);
