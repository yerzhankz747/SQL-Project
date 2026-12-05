WITH period_tx AS (
    SELECT 
        ID_client,
        Id_check,
        Sum_payment,
        DATE_FORMAT(date_new, '%Y-%m') AS ym
    FROM transactions_info
    WHERE date_new >= '2015-06-01' AND date_new <= '2016-06-01'
)
SELECT 
    ID_client,
    ROUND(AVG(Sum_payment), 2) AS avg_check,            -- средний чек за период
    ROUND(SUM(Sum_payment) / 13, 2) AS avg_month_sum,   -- средняя сумма покупок за месяц
    COUNT(Id_check) AS total_operations                 -- количество всех операций за период
FROM period_tx
GROUP BY ID_client
HAVING COUNT(DISTINCT ym) = 13
ORDER BY ID_client;

WITH monthly_stats AS (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS ym,
        AVG(Sum_payment) AS avg_check,
        COUNT(Id_check) AS ops_count,
        COUNT(DISTINCT ID_client) AS active_clients,
        SUM(Sum_payment) AS total_sum
    FROM transactions_info
    WHERE date_new >= '2015-06-01' AND date_new <= '2016-06-01'
    GROUP BY DATE_FORMAT(date_new, '%Y-%m')
)
SELECT 
    ym AS month,
    ROUND(avg_check, 2) AS avg_check_month,                                        -- a) средняя сумма чека в месяц
    ops_count AS operations_in_month,                                              -- b) количество операций в месяц
    ROUND(AVG(ops_count) OVER(), 2) AS avg_operations_per_month,                   -- b) среднее кол-во операций в месяц
    active_clients AS clients_in_month,                                            -- c) кол-во клиентов в месяц
    ROUND(AVG(active_clients) OVER(), 2) AS avg_clients_per_month,                 -- c) среднее кол-во клиентов в месяц
    ROUND(ops_count * 100.0 / SUM(ops_count) OVER(), 2) AS ops_share_year_pct,     -- d) доля от общего кол-ва операций за период (%)
    ROUND(total_sum * 100.0 / SUM(total_sum) OVER(), 2) AS sum_share_year_pct      -- d) доля в месяц от общей суммы операций (%)
FROM monthly_stats
ORDER BY ym;

WITH tx_gender AS (
    SELECT 
        DATE_FORMAT(t.date_new, '%Y-%m') AS ym,
        COALESCE(NULLIF(TRIM(c.Gender), ''), 'NA') AS gender_grp,
        t.ID_client,
        t.Id_check,
        t.Sum_payment
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01' AND t.date_new <= '2016-06-01'
),
grouped AS (
    SELECT 
        ym,
        gender_grp,
        COUNT(DISTINCT ID_client) AS clients_cnt,
        COUNT(Id_check) AS ops_cnt,
        SUM(Sum_payment) AS sum_amt
    FROM tx_gender
    GROUP BY ym, gender_grp
)
SELECT 
    ym AS month,
    gender_grp AS gender,
    clients_cnt,
    ROUND(clients_cnt * 100.0 / SUM(clients_cnt) OVER(PARTITION BY ym), 2) AS clients_share_pct, -- % клиентов M/F/NA в месяце
    ops_cnt,
    ROUND(ops_cnt * 100.0 / SUM(ops_cnt) OVER(PARTITION BY ym), 2) AS ops_share_pct,             -- % операций M/F/NA в месяце
    ROUND(sum_amt, 2) AS total_spent,
    ROUND(sum_amt * 100.0 / SUM(sum_amt) OVER(PARTITION BY ym), 2) AS spend_share_pct            -- доля затрат M/F/NA в месяце (%)
FROM grouped
ORDER BY ym, gender_grp;

--- Возрастные группы (шаг 10 лет + NA)

WITH tx_age AS (
    SELECT 
        CASE 
            WHEN c.Age IS NULL THEN 'NA'
            ELSE CONCAT(FLOOR(c.Age / 10) * 10, '-', FLOOR(c.Age / 10) * 10 + 9)
        END AS age_group,
        t.Id_check,
        t.Sum_payment
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01' AND t.date_new <= '2016-06-01'
),
agg AS (
    SELECT 
        age_group,
        COUNT(Id_check) AS total_ops,
        SUM(Sum_payment) AS total_sum,
        AVG(Sum_payment) AS avg_check
    FROM tx_age
    GROUP BY age_group
)
SELECT 
    age_group,
    total_ops,
    ROUND(total_ops * 100.0 / SUM(total_ops) OVER(), 2) AS ops_share_pct,
    ROUND(total_sum, 2) AS total_sum,
    ROUND(total_sum * 100.0 / SUM(total_sum) OVER(), 2) AS sum_share_pct,
    ROUND(avg_check, 2) AS avg_check
FROM agg
ORDER BY age_group = 'NA', age_group;

--- Поквартально (средние показатели и % соотношение внутри квартала)

WITH tx_quarter_age AS (
    SELECT 
        CONCAT(YEAR(t.date_new), '-Q', QUARTER(t.date_new)) AS year_quarter,
        CASE 
            WHEN c.Age IS NULL THEN 'NA'
            ELSE CONCAT(FLOOR(c.Age / 10) * 10, '-', FLOOR(c.Age / 10) * 10 + 9)
        END AS age_group,
        t.ID_client,
        t.Id_check,
        t.Sum_payment
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01' AND t.date_new <= '2016-06-01'
),
q_agg AS (
    SELECT 
        year_quarter,
        age_group,
        COUNT(Id_check) AS q_ops,
        SUM(Sum_payment) AS q_sum,
        AVG(Sum_payment) AS q_avg_check,
        COUNT(DISTINCT ID_client) AS q_clients
    FROM tx_quarter_age
    GROUP BY year_quarter, age_group
)
SELECT 
    year_quarter,
    age_group,
    q_ops AS operations_cnt,
    ROUND(q_ops * 100.0 / SUM(q_ops) OVER(PARTITION BY year_quarter), 2) AS ops_share_in_q_pct,     -- % операций в квартале
    ROUND(q_sum, 2) AS total_sum,
    ROUND(q_sum * 100.0 / SUM(q_sum) OVER(PARTITION BY year_quarter), 2) AS sum_share_in_q_pct,     -- % суммы в квартале
    ROUND(q_avg_check, 2) AS avg_check,                                                           -- средний чек в квартале
    ROUND(q_sum / q_clients, 2) AS avg_sum_per_client,                                            -- средняя сумма на клиента в квартале
    ROUND(q_ops * 1.0 / q_clients, 2) AS avg_ops_per_client                                       -- среднее кол-во операций на клиента
FROM q_agg
ORDER BY year_quarter, age_group = 'NA', age_group;