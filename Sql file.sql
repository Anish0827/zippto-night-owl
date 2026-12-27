-- question 1. How many delivered orders are there after cleaning (all 16 weeks)?
USE zippto_night_owl;

SELECT
    COUNT(*) AS total_delivered_orders
FROM orders
WHERE status = 'DELIVERED'
  AND is_test = 0;

-- Question 2. Net GMV (GMV minus refunds) by city since launch, ranked.
USE zippto_night_owl;

SELECT
    city,

    ROUND(
        SUM(CASE
            WHEN status = 'DELIVERED' THEN gmv
            ELSE 0
        END), 2
    ) AS gross_gmv,

    ROUND(
        -SUM(CASE
            WHEN status = 'REFUNDED' THEN gmv
            ELSE 0
        END), 2
    ) AS refunded_gmv,

    ROUND(
        SUM(CASE
            WHEN status IN ('DELIVERED', 'REFUNDED')
            THEN gmv
            ELSE 0
        END), 2
    ) AS net_gmv

FROM orders

WHERE created_at_ist >= '2026-09-28 00:00:00'
  AND status IN ('DELIVERED', 'REFUNDED')
  AND is_test = 0

GROUP BY city

ORDER BY net_gmv DESC;

-- Question 3. Share of orders since launch that are night orders (%)?


SELECT

    COUNT(*) AS total_delivered_orders,

    SUM(
        CASE
            WHEN HOUR(created_at_ist) BETWEEN 0 AND 3
            THEN 1
            ELSE 0
        END
    ) AS night_orders,

    ROUND(
        SUM(
            CASE
                WHEN HOUR(created_at_ist) BETWEEN 0 AND 3
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS night_order_share_percentage

FROM orders

WHERE created_at_ist >= '2026-09-28 00:00:00'
  AND status = 'DELIVERED'
  AND is_test = 0;
  
  -- Question 4. Average order value (GMV) of night and of day orders since launch.
  
  -- QUESTION 4: Average Order Value (Night vs Day)

SELECT
    CASE
        WHEN HOUR(created_at_ist) BETWEEN 0 AND 3
            THEN 'Night'
        ELSE 'Day'
    END AS hour_band,

    COUNT(*) AS total_orders,

    ROUND(SUM(gmv), 2) AS total_gmv,

    ROUND(AVG(gmv), 2) AS average_order_value

FROM orders

WHERE created_at_ist >= '2026-09-28 00:00:00'
  AND status = 'DELIVERED'
  AND is_test = 0

GROUP BY hour_band

ORDER BY
    CASE
        WHEN hour_band = 'Night' THEN 1
        ELSE 2
    END;
    
    -- Question 5 On-time % (delivered within the promised minutes) for night and day orders since launch.
    
-- QUESTION 5: On-time Delivery Percentage (Night vs Day)

SELECT
    CASE
        WHEN HOUR(created_at_ist) BETWEEN 0 AND 3
            THEN 'Night'
        ELSE 'Day'
    END AS hour_band,

    COUNT(*) AS total_delivered_orders,

    COUNT(delivered_minutes) AS valid_delivery_records,

    SUM(
        CASE
            WHEN delivered_minutes <= promised_minutes
            THEN 1
            ELSE 0
        END
    ) AS on_time_orders,

    COUNT(*) - COUNT(delivered_minutes)
        AS missing_delivery_time,

    ROUND(
        SUM(
            CASE
                WHEN delivered_minutes <= promised_minutes
                THEN 1
                ELSE 0
            END
        ) * 100.0 / NULLIF(COUNT(delivered_minutes), 0),
        2
    ) AS on_time_percentage

FROM orders

WHERE created_at_ist >= '2026-09-28 00:00:00'
  AND status = 'DELIVERED'
  AND is_test = 0

GROUP BY hour_band

ORDER BY
    CASE
        WHEN hour_band = 'Night' THEN 1
        ELSE 2
    END;
    
    

-- QUESTION 6: Contribution Margin per Order (Night vs Day)

-- Q7. Which city has the most negative contribution margin per night order?
--

WITH date_range AS (
    SELECT
        DATE('2026-09-28') AS launch_date,
        (
            SELECT MAX(DATE(created_at_ist))
            FROM orders
            WHERE created_at_ist >= '2026-09-28 00:00:00'
              AND is_test = 0
        ) AS end_date
),

calendar AS (
    SELECT
        DATEDIFF(end_date, launch_date) + 1 AS total_nights
    FROM date_range
),

city_store_cost AS (
    SELECT
        s.city,
        COUNT(*) * MAX(c.total_nights) *
        MAX(cs.night_store_cost_per_store_per_night_inr)
            AS total_night_store_cost
    FROM stores s
    CROSS JOIN calendar c
    CROSS JOIN cost_sheet cs
    WHERE s.night_enabled = 1
    GROUP BY s.city
),

night_economics AS (
    SELECT
        o.city,
        COUNT(*) AS night_orders,

        SUM(
            (o.gmv - o.discount) *
            cs.gross_margin_on_goods + o.delivery_fee
        ) AS net_revenue,

        SUM(rc.rider_cost_per_order) AS rider_cost,

        SUM(cs.packaging_cost_per_order) AS packaging_cost

    FROM orders o

    JOIN rider_cost rc
        ON rc.hour = HOUR(o.created_at_ist)

    CROSS JOIN cost_sheet cs

    WHERE o.created_at_ist >= '2026-09-28 00:00:00'
      AND HOUR(o.created_at_ist) BETWEEN 0 AND 3
      AND o.status = 'DELIVERED'
      AND o.is_test = 0

    GROUP BY o.city
)

SELECT
    n.city,
    n.night_orders,

    ROUND(c.total_night_store_cost, 2)
        AS night_store_cost,

    ROUND(
        (
            n.net_revenue
            - n.rider_cost
            - n.packaging_cost
            - c.total_night_store_cost
        ), 2
    ) AS total_contribution_margin,

    ROUND(
        (
            n.net_revenue
            - n.rider_cost
            - n.packaging_cost
            - c.total_night_store_cost
        ) / n.night_orders,
        2
    ) AS contribution_margin_per_night_order

FROM night_economics n

JOIN city_store_cost c
    ON n.city = c.city

ORDER BY contribution_margin_per_night_order ASC;

-- Question 8 Night repeat rate: of customers with a night order since launch, what % placed 2 or more?


WITH customer_night_orders AS (
    SELECT
        customer_id,
        COUNT(DISTINCT order_id) AS night_order_count

    FROM orders

    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND HOUR(created_at_ist) BETWEEN 0 AND 3
      AND status = 'DELIVERED'
      AND is_test = 0

    GROUP BY customer_id
)

SELECT
    COUNT(*) AS total_night_customers,

    SUM(
        CASE
            WHEN night_order_count >= 2 THEN 1
            ELSE 0
        END
    ) AS repeat_customers,

    ROUND(
        SUM(
            CASE
                WHEN night_order_count >= 2 THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS night_repeat_rate_percentage

FROM customer_night_orders;



-- QUESTION 9: Refund Rate for Night and Day Orders

WITH delivered_orders AS (
    SELECT
        order_id,
        gmv,
        CASE
            WHEN HOUR(created_at_ist) BETWEEN 0 AND 3
                THEN 'Night'
            ELSE 'Day'
        END AS hour_band
    FROM orders
    WHERE created_at_ist >= '2026-09-28 00:00:00'
      AND status = 'DELIVERED'
      AND is_test = 0
),

refunds AS (
    SELECT
        order_id,
        SUM(ABS(gmv)) AS refunded_gmv
    FROM orders
    WHERE status = 'REFUNDED'
      AND is_test = 0
    GROUP BY order_id
)

SELECT
    d.hour_band,

    ROUND(SUM(d.gmv), 2) AS total_gmv,

    ROUND(SUM(COALESCE(r.refunded_gmv, 0)), 2)
        AS refunded_gmv,

    ROUND(
        SUM(COALESCE(r.refunded_gmv, 0))
        * 100.0 / NULLIF(SUM(d.gmv), 0),
        2
    ) AS refund_rate_percentage

FROM delivered_orders d

LEFT JOIN refunds r
    ON d.order_id = r.order_id

GROUP BY d.hour_band

ORDER BY FIELD(d.hour_band, 'Night', 'Day');

-- QUESTION 12: Night Orders per Assigned User and % Lift

WITH user_night_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,

        COUNT(DISTINCT o.order_id) AS night_orders

    FROM experiment_assignment a

    LEFT JOIN orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= '2026-09-28 00:00:00'
        AND o.created_at_ist >= a.assigned_at
        AND HOUR(o.created_at_ist) BETWEEN 0 AND 3
        AND o.status = 'DELIVERED'
        AND o.is_test = 0

    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_metrics AS (
    SELECT
        experiment_group,

        COUNT(*) AS assigned_users,

        SUM(night_orders) AS total_night_orders,

        ROUND(
            SUM(night_orders) * 1.0 / COUNT(*),
            4
        ) AS night_orders_per_assigned_user

    FROM user_night_orders
    GROUP BY experiment_group
)

SELECT
    experiment_group,
    assigned_users,
    total_night_orders,
    night_orders_per_assigned_user,

    ROUND(
        (
            (
                SELECT night_orders_per_assigned_user
                FROM group_metrics
                WHERE experiment_group = 'free_delivery'
            )
            /
            NULLIF(
                (
                    SELECT night_orders_per_assigned_user
                    FROM group_metrics
                    WHERE experiment_group = 'control'
                ), 0
            ) - 1
        ) * 100,
        2
    ) AS lift_vs_control_percentage

FROM group_metrics

ORDER BY FIELD(experiment_group, 'control', 'free_delivery');

-- 3. Inspect the experiment data
SELECT *
FROM experiment_assignment
LIMIT 10;
-- QUESTION 12: Free Delivery vs Control

WITH user_night_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(DISTINCT o.order_id) AS night_orders

    FROM experiment_assignment a

    LEFT JOIN orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= '2026-09-28 00:00:00'
        AND o.created_at_ist >= a.assigned_at
        AND HOUR(o.created_at_ist) BETWEEN 0 AND 3
        AND o.status = 'DELIVERED'
        AND o.is_test = 0

    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_metrics AS (
    SELECT
        experiment_group,
        COUNT(*) AS assigned_users,
        SUM(night_orders) AS total_night_orders,

        AVG(night_orders) AS night_orders_per_user

    FROM user_night_orders
    GROUP BY experiment_group
)

SELECT
    c.assigned_users AS control_users,
    c.total_night_orders AS control_night_orders,

    ROUND(c.night_orders_per_user, 4)
        AS control_orders_per_user,

    f.assigned_users AS free_delivery_users,
    f.total_night_orders AS free_delivery_night_orders,

    ROUND(f.night_orders_per_user, 4)
        AS free_delivery_orders_per_user,

    ROUND(
        (
            f.night_orders_per_user /
            NULLIF(c.night_orders_per_user, 0) - 1
        ) * 100,
        2
    ) AS lift_percentage

FROM group_metrics c

CROSS JOIN group_metrics f

WHERE c.experiment_group = 'control'
  AND f.experiment_group = 'free_delivery';
-- QUESTION 12: Night Orders per Assigned User and Lift

WITH user_night_orders AS (
    SELECT
        a.customer_id,
        a.experiment_group,
        COUNT(DISTINCT o.order_id) AS night_orders

    FROM experiment_assignment a

    LEFT JOIN orders o
        ON a.customer_id = o.customer_id
        AND o.created_at_ist >= '2026-09-28 00:00:00'
        AND o.created_at_ist >= a.assigned_at
        AND HOUR(o.created_at_ist) BETWEEN 0 AND 3
        AND o.status = 'DELIVERED'
        AND o.is_test = 0

    WHERE a.experiment_group IN ('control', 'free_delivery')

    GROUP BY
        a.customer_id,
        a.experiment_group
),

group_metrics AS (
    SELECT
        experiment_group,
        COUNT(DISTINCT customer_id) AS assigned_users,
        SUM(night_orders) AS total_night_orders,
        AVG(night_orders) AS orders_per_user

    FROM user_night_orders
    GROUP BY experiment_group
)

SELECT
    MAX(CASE WHEN experiment_group = 'control'
        THEN assigned_users END) AS control_users,

    MAX(CASE WHEN experiment_group = 'control'
        THEN total_night_orders END) AS control_night_orders,

    ROUND(MAX(CASE WHEN experiment_group = 'control'
        THEN orders_per_user END), 4) AS control_orders_per_user,

    MAX(CASE WHEN experiment_group = 'free_delivery'
        THEN assigned_users END) AS free_delivery_users,

    MAX(CASE WHEN experiment_group = 'free_delivery'
        THEN total_night_orders END) AS free_delivery_night_orders,

    ROUND(MAX(CASE WHEN experiment_group = 'free_delivery'
        THEN orders_per_user END), 4) AS free_delivery_orders_per_user,

    ROUND(
        (
            MAX(CASE WHEN experiment_group = 'free_delivery'
                THEN orders_per_user END)
            /
            NULLIF(
                MAX(CASE WHEN experiment_group = 'control'
                    THEN orders_per_user END), 0
            ) - 1
        ) * 100,
        2
    ) AS lift_percentage

FROM group_metrics;
-- M4: Experiment Randomisation Check

SELECT
    experiment_group,
    COUNT(*) AS assigned_users,
    COUNT(DISTINCT customer_id) AS unique_users,
    MIN(assigned_at) AS first_assignment,
    MAX(assigned_at) AS last_assignment
FROM experiment_assignment
GROUP BY experiment_group
ORDER BY experiment_group;
