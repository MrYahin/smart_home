-- Add to the SELECT list in auto_info; $1 is the vehicle key.
-- A recurring check uses a rule_key matching its completed task_type.
COALESCE((
    SELECT jsonb_agg(
        jsonb_build_object(
            'rule_key', r.rule_key,
            'system_key', r.system_key,
            'title', r.title,
            'detail', r.detail,
            'last_completed_on', (m.completed_at AT TIME ZONE 'Europe/Moscow')::date,
            'last_completed_odometer_km', m.completed_odometer_km,
            'due_on', CASE
                WHEN r.interval_months IS NOT NULL THEN
                    ((m.completed_at AT TIME ZONE 'Europe/Moscow')::date
                      + make_interval(months => r.interval_months))::date
            END,
            'due_odometer_km', m.completed_odometer_km + r.interval_km
        ) ORDER BY r.rule_key
    )
    FROM vehicle.system_check_rules AS r
    JOIN vehicle.registry AS v ON v.id = r.vehicle_id
    LEFT JOIN LATERAL (
        SELECT t.completed_at, t.completed_odometer_km
        FROM vehicle.maintenance_tasks AS t
        WHERE t.vehicle_id = r.vehicle_id
          AND t.task_type = r.rule_key
          AND t.status = 'completed'
        ORDER BY t.completed_at DESC, t.id DESC
        LIMIT 1
    ) AS m ON true
    WHERE v.vehicle_key = $1
      AND r.enabled
), '[]'::jsonb) AS system_check_plan
