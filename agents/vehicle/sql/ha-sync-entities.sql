-- Run after 002-ha-sync-and-check-rules.sql and configure the corresponding HA helpers.
INSERT INTO vehicle.ha_sync_entities (entity_id, name, service, format, source)
VALUES
    ('input_number.vehicle_odometer', 'Пробег', 'input_number/set_value', 'integer',
     'Подтверждённый текущий пробег в километрах'),
    ('input_text.vehicle_osago', 'ОСАГО', 'input_text/set_value', 'insurance_policy',
     'Действующий полис ОСАГО из массива insurance')
ON CONFLICT (entity_id) DO NOTHING;

INSERT INTO vehicle.ha_sync_entities (entity_id, name, service, format, source)
SELECT
    'input_text.vehicle_' || system_key || '_status',
    'Состояние системы — ' || label,
    'input_text/set_value',
    'text',
    'Оценка по наблюдениям и задачам todo.vehicle_plan с меткой [system:' || system_key
        || ']. Формат JSON: status — ok, check или critical; detail — короткая причина или что проверить.'
FROM vehicle.system_types
WHERE system_key IN (
    'engine', 'cvt', 'cooling', 'brakes', 'steering',
    'suspension', 'tires', 'electrical', 'diagnostics'
)
ON CONFLICT (entity_id) DO NOTHING;
