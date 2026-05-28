-- Nivel 1 - ej 1

SELECT t.*, c.* 
FROM `sprint3-analytics-frank.sprint3_silver.transactions_clean` t
JOIN `sprint3-analytics-frank.sprint3_silver.companies_clean` c
ON t.business_id = c.company_id
WHERE timestamp IN ('2022-03-12') AND country = "Germany";


-- Nivel 1 - ej 2

CREATE OR REPLACE TABLE sprint3-analytics-frank.sprint3_silver.transactions_recent AS 
SELECT 
  * EXCEPT (timestamp),
  TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL CAST(RAND() * 50 AS INT64) DAY) as timestamp
FROM `sprint3-analytics-frank.sprint3_silver.transactions_clean`;


CREATE OR REPLACE TABLE `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized` 
PARTITION BY DATE(timestamp)
CLUSTER BY business_id
AS 
SELECT *
FROM `sprint3-analytics-frank.sprint3_silver.transactions_recent`;


-- Nivel 1 - ej 3
SELECT *
FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized`
WHERE DATE(timestamp) >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY);

SELECT *
FROM `sprint3-analytics-frank.sprint3_silver.transactions_recent`
WHERE DATE(timestamp) >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY);

-- Nivel 1 - ej 4


CREATE OR REPLACE MATERIALIZED VIEW `sprint3-analytics-frank.sprint3_gold.my_daily_sales`
AS
SELECT
  DATE(timestamp) AS fecha,
  SUM(amount) AS total_ventas,
  AVG(amount) AS media_ventas,
  COUNT(*) AS transacciones
FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized`
WHERE declined = "0"
GROUP BY fecha;


SELECT *
FROM `sprint3-analytics-frank.sprint3_gold.my_daily_sales`
ORDER BY fecha DESC
LIMIT 10;


-- Nivel 2 - ej1

WITH VIP_Stats AS (
SELECT 

  c.user_id,
  ROUND(SUM(amount), 2) AS total_gastat,
  COUNT(*) AS num_compres,
  ROUND(AVG(amount), 2) AS tiquet_mig,
  MAX(amount) AS max_compra
  
FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized` t
JOIN `sprint3-analytics-frank.sprint3_silver.credit_cards_clean` c
 ON  t.card_id = c.card_id

WHERE declined = "0"
GROUP BY c.user_id
HAVING SUM(amount) > 500
)

SELECT

  v.user_id,
  CONCAT(u.name, " ", u.surname) AS nom_complet,
  u.email,
  v.num_compres,
  v.tiquet_mig,
  v.max_compra,
  v.total_gastat

FROM VIP_Stats v
JOIN `sprint3-analytics-frank.sprint3_silver.users_combined` u
  ON v.user_id = u.user_id
ORDER BY total_gastat DESC;


-- Nivel 2 - ej2

SELECT

  fecha,
  total_ventas,
  LAG(total_ventas) OVER (ORDER BY fecha) AS ventas_ayer,
  ROUND(
  ((total_ventas - LAG(total_ventas) OVER (ORDER BY fecha)) / LAG(total_ventas) OVER (ORDER BY fecha)) * 100, 2) AS diff_porcentual

  FROM `sprint3-analytics-frank.sprint3_gold.my_daily_sales`;


-- Nivel 2 - ej 3

SELECT

  fecha,
  ROUND(total_ventas, 2) AS ventas_dia,
  ROUND(
  (SUM(total_ventas) OVER (PARTITION BY EXTRACT(YEAR FROM fecha) ORDER BY fecha
  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)), 2) AS ventas_acumuladas_YTD

FROM `sprint3-analytics-frank.sprint3_gold.my_daily_sales`
ORDER BY fecha DESC;

-- Nivel 2 -ej 4

WITH tercera_compra AS (

SELECT
  
  t.timestamp,
  t.amount,
  c.user_id,
  ROW_NUMBER() OVER (PARTITION BY c.user_id ORDER BY t.timestamp) AS num_compra

FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized` AS t
JOIN `sprint3-analytics-frank.sprint3_silver.credit_cards_clean` AS c
ON t.card_id = c.card_id

QUALIFY num_compra <= 3

),

media_user AS (

SELECT t.user_id, ROUND(AVG(t.amount), 2) AS media_3compras
FROM tercera_compra t
GROUP BY 1

)

SELECT
  u.user_id,
  CONCAT(u.name, " ", u.surname) AS nom_complet,
  u.email,
  DATE(t.timestamp) AS fecha_3a_compra,
  t.amount AS importe_3a_compra,
  m.media_3compras

FROM tercera_compra t
JOIN media_user m
ON t.user_id = m.user_id

JOIN `sprint3-analytics-frank.sprint3_silver.users_combined` u
ON t.user_id = u.user_id

ORDER BY timestamp DESC;


-- NV3 - ej 1

CREATE OR REPLACE TABLE `sprint3-analytics-frank.sprint3_gold.dim_transactions_flat` AS

SELECT 
  t.transaction_id AS transaction_id,
  DATE(t.timestamp) AS timestamp,
  t.amount AS total_ticket,
  CAST(product_id AS STRING) AS SKU_producto,
  p.name AS product_name,
  p.price AS product_price

FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized` t
CROSS JOIN 
  UNNEST (t.product_id)  AS product_id
JOIN `sprint3-analytics-frank.sprint3_silver.products_clean` p
  ON CAST(product_id AS STRING) = CAST(p.product_id AS STRING)
WHERE t.declined = '0';


  -- Consulta 
  SELECT *
  FROM `sprint3-analytics-frank.sprint3_gold.dim_transactions_flat`
  ORDER BY transaction_id;



-- NV3 - ej 2

SELECT sku_producto, product_name, count(transaction_id) AS veces_vendido, ROUND(SUM(product_price), 2) AS total_monto_generado
FROM `sprint3-analytics-frank.sprint3_gold.dim_transactions_flat`
GROUP BY sku_producto, product_name
ORDER BY count(transaction_id) DESC
LIMIT 5;


-- N3 - ej 3

CREATE OR REPLACE FUNCTION `sprint3-analytics-frank.sprint3_gold.IVA`(amount FLOAT64)
RETURNS FLOAT64 AS (

  ROUND((amount * 1.21), 2)

);


CREATE OR REPLACE TABLE `sprint3-analytics-frank.sprint3_gold.dim_transactions_flat` AS

SELECT
  transaction_id,
  DATE(timestamp) AS fecha,
  t.amount AS total_ticket,
  t.product_id AS SKU_producto,
  p.name,
  p.price,

  `sprint3-analytics-frank.sprint3_gold.IVA` (p.price) AS product_price_tax_inc

FROM `sprint3-analytics-frank.sprint3_gold.fact_transactions_optimized` t
CROSS JOIN UNNEST (product_id) AS SKU_producto
JOIN `sprint3-analytics-frank.sprint3_silver.products_clean` p
  ON SKU_producto = p.product_id
WHERE declined = "0";
