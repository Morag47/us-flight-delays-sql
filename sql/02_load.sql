-- =============================================================
-- US Flight Delays · 02_load.sql (PostgreSQL)
-- Carga los CSV a staging y llena el modelo estrella.
-- Requisitos: haber corrido 01_schema.sql y tener los CSV descomprimidos
-- en C:/AV_Project/data/raw y data/lookups (rutas con / aunque sea Windows).
-- =============================================================

SET search_path TO flights;

-- -------------------------------------------------------------
-- 1. CSV → staging
--    COPY lee el archivo desde el servidor de Postgres.
--    FORMAT csv entiende las comillas ("Los Angeles, CA") y los vacíos los deja en NULL.
-- -------------------------------------------------------------
TRUNCATE stg_ontime, stg_carriers, stg_airports, stg_cancellation;

COPY stg_ontime FROM 'C:/AV_Project/data/raw/vuelos_2026_07_julio.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');
COPY stg_ontime FROM 'C:/AV_Project/data/raw/vuelos_2026_08_agosto.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');
COPY stg_ontime FROM 'C:/AV_Project/data/raw/vuelos_2026_09_septiembre.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');

COPY stg_carriers     FROM 'C:/AV_Project/data/lookups/L_UNIQUE_CARRIERS.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');
COPY stg_airports     FROM 'C:/AV_Project/data/lookups/L_AIRPORT_ID.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');
COPY stg_cancellation FROM 'C:/AV_Project/data/lookups/L_CANCELLATION.csv'
    WITH (FORMAT csv, HEADER true, ENCODING 'LATIN1');

-- Esperado: 1.810.625
SELECT COUNT(*) AS staged_flights FROM stg_ontime;

-- -------------------------------------------------------------
-- 2. Vaciar el modelo para poder recargar
--    TRUNCATE de varias tablas a la vez no choca con las FOREIGN KEY.
-- -------------------------------------------------------------
TRUNCATE fact_flights, dim_date, dim_carrier, dim_airport, dim_cancellation;

-- -------------------------------------------------------------
-- 3. Dimensiones (antes que los hechos, por las FOREIGN KEY)
-- -------------------------------------------------------------

-- Fechas: "7/1/2026 12:00:00 AM" → split_part corta en el primer espacio → TO_DATE
INSERT INTO dim_date
SELECT d,
       EXTRACT(YEAR    FROM d),
       EXTRACT(MONTH   FROM d),
       TO_CHAR(d, 'FMMonth'),         -- FM quita los espacios de relleno: "July"
       EXTRACT(DAY     FROM d),
       EXTRACT(ISODOW  FROM d),       -- ISODOW: 1 = lunes … 7 = domingo
       TO_CHAR(d, 'FMDay'),           -- "Wednesday"
       EXTRACT(ISODOW  FROM d) >= 6
FROM (
    SELECT DISTINCT TO_DATE(split_part(fl_date, ' ', 1), 'MM/DD/YYYY') AS d
    FROM stg_ontime
) AS t;

-- Solo las aerolíneas que vuelan en los datos (el lookup trae 1.780)
INSERT INTO dim_carrier (carrier_code, carrier_name)
SELECT code, description
FROM stg_carriers
WHERE code IN (SELECT DISTINCT op_unique_carrier FROM stg_ontime);

-- Aeropuertos de origen + destino. El lookup viene así: "Los Angeles, CA: Los Angeles International"
-- regexp_replace quita todo hasta el primer ": " y deja solo el nombre.
INSERT INTO dim_airport (airport_id, iata_code, airport_name, city_name, state_abr)
SELECT a.airport_id::INT,
       MAX(a.iata_code),
       MAX(regexp_replace(l.description, '^[^:]*: ', '')),
       MAX(a.city_name),
       MAX(a.state_abr)
FROM (
    SELECT origin_airport_id AS airport_id, origin AS iata_code,
           origin_city_name  AS city_name,  origin_state_abr AS state_abr
    FROM stg_ontime
    UNION
    SELECT dest_airport_id, dest, dest_city_name, dest_state_abr
    FROM stg_ontime
) AS a
LEFT JOIN stg_airports l ON l.code = a.airport_id
GROUP BY a.airport_id;

INSERT INTO dim_cancellation (cancellation_code, reason)
SELECT code, description FROM stg_cancellation;

-- -------------------------------------------------------------
-- 4. Hechos: texto → tipos correctos
--    ::tipo        convierte (cast). "27.00"::NUMERIC → 27.00
--    ROUND(...)    quita los decimales antes de pasar a SMALLINT
--    x::NUMERIC = 1  pasa "1.00" / "0.00" a true / false
--    Los vacíos ya llegan como NULL, y un cast de NULL da NULL.
-- -------------------------------------------------------------
INSERT INTO fact_flights (
    flight_date, carrier_code, flight_number, tail_num,
    origin_airport_id, dest_airport_id,
    crs_dep_time, dep_hour, dep_time, dep_delay, dep_del15,
    crs_arr_time, arr_time, arr_delay, arr_del15,
    cancelled, cancellation_code, diverted,
    air_time, distance,
    carrier_delay, weather_delay, nas_delay, security_delay, late_aircraft_delay
)
SELECT
    TO_DATE(split_part(fl_date, ' ', 1), 'MM/DD/YYYY'),
    op_unique_carrier,
    op_carrier_fl_num::SMALLINT,
    tail_num,
    origin_airport_id::INT,
    dest_airport_id::INT,
    crs_dep_time::SMALLINT,
    (crs_dep_time::INT / 100) % 24,        -- 2230 → 22; 2400 (medianoche) → 0
    dep_time::SMALLINT,
    ROUND(dep_delay::NUMERIC)::SMALLINT,
    dep_del15::NUMERIC = 1,
    crs_arr_time::SMALLINT,
    arr_time::SMALLINT,
    ROUND(arr_delay::NUMERIC)::SMALLINT,
    arr_del15::NUMERIC = 1,
    cancelled::NUMERIC = 1,
    cancellation_code,
    diverted::NUMERIC = 1,
    ROUND(air_time::NUMERIC)::SMALLINT,
    ROUND(distance::NUMERIC)::SMALLINT,
    ROUND(carrier_delay::NUMERIC)::SMALLINT,
    ROUND(weather_delay::NUMERIC)::SMALLINT,
    ROUND(nas_delay::NUMERIC)::SMALLINT,
    ROUND(security_delay::NUMERIC)::SMALLINT,
    ROUND(late_aircraft_delay::NUMERIC)::SMALLINT
FROM stg_ontime;

-- -------------------------------------------------------------
-- 5. Verificación
-- -------------------------------------------------------------
SELECT 'fact_flights' AS tabla, COUNT(*) AS filas FROM fact_flights   -- 1.810.625
UNION ALL SELECT 'dim_date',         COUNT(*) FROM dim_date           -- 92
UNION ALL SELECT 'dim_carrier',      COUNT(*) FROM dim_carrier        -- 12
UNION ALL SELECT 'dim_airport',      COUNT(*) FROM dim_airport        -- ~352
UNION ALL SELECT 'dim_cancellation', COUNT(*) FROM dim_cancellation;  -- 4

SELECT d.month_name, COUNT(*) AS vuelos
FROM fact_flights f
JOIN dim_date d ON d.date_key = f.flight_date
GROUP BY d.month, d.month_name
ORDER BY d.month;

-- Opcional, cuando todo cuadre: liberar espacio
-- TRUNCATE stg_ontime;
