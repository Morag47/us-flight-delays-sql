SET search_path TO flights;

-- Pregunta 1: ¿qué aerolíneas son las más y las menos puntuales?
SELECT c.carrier_name,
       COUNT(*) AS operated_flights,
       COUNT(*) FILTER (WHERE NOT f.arr_del15) AS on_time_flights,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT f.arr_del15) / COUNT(*), 1) AS on_time_pct
FROM fact_flights f
JOIN dim_carrier c ON c.carrier_code = f.carrier_code
WHERE NOT f.cancelled AND NOT f.diverted
GROUP BY c.carrier_name
ORDER BY on_time_pct DESC;

-- Pregunta 2a: ¿qué aerolíneas cancelan más vuelos?
SELECT c.carrier_name,
       COUNT(*) AS scheduled_flights,
       COUNT(*) FILTER (WHERE f.cancelled) AS cancelled_flights,
       ROUND(100.0 * COUNT(*) FILTER (WHERE f.cancelled) / COUNT(*), 2) AS cancel_pct
FROM fact_flights f
JOIN dim_carrier c ON c.carrier_code = f.carrier_code
GROUP BY c.carrier_name
ORDER BY cancel_pct DESC;

-- Pregunta 2b: ¿por qué cancelan?
SELECT c.carrier_name,
       r.reason,
       COUNT(*) AS cancelled_flights
FROM fact_flights f
JOIN dim_carrier c      ON c.carrier_code      = f.carrier_code
JOIN dim_cancellation r ON r.cancellation_code = f.cancellation_code
WHERE f.cancelled
GROUP BY c.carrier_name, r.reason
ORDER BY c.carrier_name, cancelled_flights DESC;

-- Pregunta 3: ¿qué rutas tienen los peores retrasos? (rutas con 300+ vuelos)
SELECT o.iata_code AS origin,        
       d.iata_code AS destination,                 
       COUNT(*)    AS operated_flights,             -- vuelos de la ruta
       ROUND(AVG(f.arr_delay), 1) AS avg_arr_delay  -- retraso medio en minutos
FROM fact_flights f
JOIN dim_airport o ON o.airport_id = f.origin_airport_id   -- 1.er join: origen
JOIN dim_airport d ON d.airport_id = f.dest_airport_id     -- 2.º join: destino
WHERE NOT f.cancelled AND NOT f.diverted                   -- solo vuelos operados
GROUP BY o.iata_code, d.iata_code                          -- una fila por ruta
HAVING COUNT(*) >= 300                                     -- filtro sobre el grupo
ORDER BY avg_arr_delay DESC                                -- peores primero
LIMIT 10;                                                  -- top 10