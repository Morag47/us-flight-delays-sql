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