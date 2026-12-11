-- Миграция для PostgreSQL 18, база smart_home, схема vehicle.
-- Выполнять от роли, которая может создать схему и является владельцем её объектов.
-- Повторный запуск сохраняет записи владельца и добавляет отсутствующие справочники.
-- Карточка в smart_home и транспортный агент personal_assistant могут читать эту схему.

BEGIN;

CREATE SCHEMA IF NOT EXISTS vehicle;

CREATE TABLE IF NOT EXISTS vehicle.registry (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_key text NOT NULL UNIQUE CHECK (btrim(vehicle_key) <> ''),
    make text NOT NULL CHECK (btrim(make) <> ''),
    model text NOT NULL CHECK (btrim(model) <> ''),
    model_year smallint CHECK (model_year BETWEEN 1886 AND 2200),
    engine_displacement_l numeric(3,1) CHECK (engine_displacement_l > 0),
    engine_description text,
    fuel_type text,
    transmission text,
    drive_type text,
    source_ref text NOT NULL CHECK (btrim(source_ref) <> ''),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS vehicle.task_types (
    task_type text PRIMARY KEY CHECK (btrim(task_type) <> ''),
    label text NOT NULL CHECK (btrim(label) <> '')
);

-- Каждая назначенная работа имеет свой ключ. Повторяющиеся ТО — разные работы.
CREATE TABLE IF NOT EXISTS vehicle.maintenance_tasks (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_id bigint NOT NULL REFERENCES vehicle.registry (id),
    task_key text NOT NULL CHECK (btrim(task_key) <> ''),
    task_type text NOT NULL REFERENCES vehicle.task_types (task_type),
    title text CHECK (btrim(title) <> ''),
    detail text,
    status text NOT NULL DEFAULT 'planned'
        CHECK (status IN ('planned', 'in_progress', 'completed', 'cancelled')),
    priority text CHECK (priority IN ('low', 'normal', 'high', 'urgent')),
    due_on date,
    due_odometer_km bigint CHECK (due_odometer_km >= 0),
    completed_at timestamptz,
    completed_odometer_km bigint CHECK (completed_odometer_km >= 0),
    source text NOT NULL CHECK (btrim(source) <> ''),
    source_ref text,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (vehicle_id, task_key),
    CHECK (task_type <> 'other' OR title IS NOT NULL),
    CHECK ((status = 'completed') = (completed_at IS NOT NULL)),
    CHECK (completed_odometer_km IS NULL OR completed_at IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS vehicle.system_types (
    system_key text PRIMARY KEY CHECK (btrim(system_key) <> ''),
    label text NOT NULL CHECK (btrim(label) <> '')
);

-- Состояние системы привязано ко времени наблюдения и источнику.
-- overall — общее состояние автомобиля для цветовой индикации в Home Assistant.
CREATE TABLE IF NOT EXISTS vehicle.system_observations (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_id bigint NOT NULL REFERENCES vehicle.registry (id),
    system_key text NOT NULL REFERENCES vehicle.system_types (system_key),
    observed_at timestamptz NOT NULL,
    severity text NOT NULL
        CHECK (severity IN ('unknown', 'normal', 'warning', 'critical')),
    status_text text CHECK (btrim(status_text) <> ''),
    detail text,
    source text NOT NULL CHECK (btrim(source) <> ''),
    source_ref text,
    recorded_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (vehicle_id, system_key, observed_at, source)
);

-- Датчики и ручные источники задаются отдельно для каждого автомобиля.
-- Для числовых показаний единица фиксирована. Входные данные приводятся к ней до записи.
CREATE TABLE IF NOT EXISTS vehicle.sensors (
    vehicle_id bigint NOT NULL REFERENCES vehicle.registry (id),
    sensor_key text NOT NULL CHECK (btrim(sensor_key) <> ''),
    label text NOT NULL CHECK (btrim(label) <> ''),
    system_key text NOT NULL REFERENCES vehicle.system_types (system_key),
    value_kind text NOT NULL CHECK (value_kind IN ('numeric', 'code_list')),
    unit text CHECK (btrim(unit) <> ''),
    ha_entity_id text CHECK (ha_entity_id ~ '^[a-z0-9_]+\.[a-z0-9_]+$'),
    PRIMARY KEY (vehicle_id, sensor_key),
    UNIQUE (vehicle_id, sensor_key, value_kind),
    CHECK ((value_kind = 'numeric') = (unit IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS vehicle.sensor_readings (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_id bigint NOT NULL,
    sensor_key text NOT NULL,
    value_kind text NOT NULL,
    observed_at timestamptz NOT NULL,
    quality text NOT NULL CHECK (quality IN ('valid', 'unknown', 'unavailable')),
    numeric_value numeric CHECK (
        numeric_value NOT IN ('NaN'::numeric, 'Infinity'::numeric, '-Infinity'::numeric)
    ),
    codes jsonb CHECK (jsonb_typeof(codes) = 'array'),
    source text NOT NULL CHECK (btrim(source) <> ''),
    source_ref text,
    recorded_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (vehicle_id, sensor_key, value_kind)
        REFERENCES vehicle.sensors (vehicle_id, sensor_key, value_kind),
    UNIQUE (vehicle_id, sensor_key, observed_at, source),
    CHECK (
        (quality = 'valid' AND (
            (value_kind = 'numeric' AND numeric_value IS NOT NULL AND codes IS NULL)
            OR (value_kind = 'code_list' AND codes IS NOT NULL AND numeric_value IS NULL)
        ))
        OR (quality IN ('unknown', 'unavailable') AND numeric_value IS NULL AND codes IS NULL)
    ),
    CHECK (
        sensor_key <> 'odometer'
        OR numeric_value IS NULL
        OR (numeric_value >= 0 AND numeric_value = trunc(numeric_value))
    )
);

INSERT INTO vehicle.registry (
    vehicle_key, make, model, model_year, engine_displacement_l,
    engine_description, fuel_type, transmission, drive_type, source_ref
)
VALUES (
    'mitsubishi-eclipse-cross-2018', 'Mitsubishi', 'Eclipse Cross', 2018, 1.5,
    '1.5 Turbo', 'Бензин', 'CVT', '2WD, передний привод',
    'https://github.com/MrYahin/smart_home/blob/a819856e7fa8ed988643599397beb141a74b4821/agents/vehicle/dashboard.yaml'
)
ON CONFLICT (vehicle_key) DO NOTHING;

-- Эти строки определяют виды работ. Строки фактического плана добавляются отдельно.
INSERT INTO vehicle.task_types (task_type, label)
VALUES
    ('suspension_diagnostics', 'Диагностика подвески'),
    ('coolant_replacement', 'Замена антифриза'),
    ('oil_and_filter', 'Замена масла и фильтра'),
    ('brake_check', 'Контроль тормозов'),
    ('tire_check', 'Контроль состояния шин'),
    ('other', 'Другая работа')
ON CONFLICT (task_type) DO NOTHING;

INSERT INTO vehicle.system_types (system_key, label)
VALUES
    ('overall', 'Автомобиль'),
    ('engine', 'Двигатель'),
    ('cvt', 'CVT'),
    ('cooling', 'Охлаждение'),
    ('brakes', 'Тормоза'),
    ('steering', 'Рулевое управление'),
    ('suspension', 'Подвеска'),
    ('electrical', 'Электропитание'),
    ('diagnostics', 'Диагностика OBD'),
    ('tires', 'Шины')
ON CONFLICT (system_key) DO NOTHING;

INSERT INTO vehicle.sensors (vehicle_id, sensor_key, label, system_key, value_kind, unit, ha_entity_id)
SELECT r.id, s.sensor_key, s.label, s.system_key, s.value_kind, s.unit, s.ha_entity_id
FROM vehicle.registry AS r
CROSS JOIN (
    VALUES
        ('odometer', 'Пробег', 'overall', 'numeric', 'км', 'input_number.vehicle_odometer'),
        ('battery_voltage', 'Напряжение АКБ', 'electrical', 'numeric', 'В', NULL),
        ('coolant_temperature', 'Температура охлаждающей жидкости', 'cooling', 'numeric', '°C', NULL),
        ('obd_codes', 'Коды ошибок OBD', 'diagnostics', 'code_list', NULL, NULL),
        ('tire_pressure_fl', 'Давление, переднее левое', 'tires', 'numeric', 'кПа', NULL),
        ('tire_pressure_fr', 'Давление, переднее правое', 'tires', 'numeric', 'кПа', NULL),
        ('tire_pressure_rl', 'Давление, заднее левое', 'tires', 'numeric', 'кПа', NULL),
        ('tire_pressure_rr', 'Давление, заднее правое', 'tires', 'numeric', 'кПа', NULL)
) AS s (sensor_key, label, system_key, value_kind, unit, ha_entity_id)
WHERE r.vehicle_key = 'mitsubishi-eclipse-cross-2018'
ON CONFLICT (vehicle_id, sensor_key) DO NOTHING;

-- Числовые показания и OBD заполняются после получения настоящего состояния HA/OBD.
-- Пустой массив кодов [] означает, что источник доступен и активных кодов нет.
-- Для отсутствующего источника числовое значение и коды остаются NULL.
CREATE OR REPLACE VIEW vehicle.latest_sensor_readings AS
SELECT s.vehicle_id, s.sensor_key, s.label, s.unit, s.ha_entity_id,
       COALESCE(latest.quality, 'unknown') AS quality,
       latest.numeric_value, latest.codes, latest.observed_at, latest.source
FROM vehicle.sensors AS s
LEFT JOIN LATERAL (
    SELECT r.quality, r.numeric_value, r.codes, r.observed_at, r.source
    FROM vehicle.sensor_readings AS r
    WHERE r.vehicle_id = s.vehicle_id
      AND r.sensor_key = s.sensor_key
    ORDER BY r.observed_at DESC, r.id DESC
    LIMIT 1
) AS latest ON true;

CREATE OR REPLACE VIEW vehicle.latest_system_states AS
SELECT v.id AS vehicle_id, s.system_key, s.label,
       COALESCE(latest.severity, 'unknown') AS severity,
       latest.status_text, latest.detail, latest.observed_at, latest.source
FROM vehicle.registry AS v
CROSS JOIN vehicle.system_types AS s
LEFT JOIN LATERAL (
    SELECT o.severity, o.status_text, o.detail, o.observed_at, o.source
    FROM vehicle.system_observations AS o
    WHERE o.vehicle_id = v.id AND o.system_key = s.system_key
    ORDER BY o.observed_at DESC, o.id DESC
    LIMIT 1
) AS latest ON true;

COMMIT;

-- Проверка после установки:
-- SELECT vehicle_key, make, model, model_year FROM vehicle.registry;
-- SELECT sensor_key, quality, numeric_value, unit, ha_entity_id
-- FROM vehicle.latest_sensor_readings ORDER BY sensor_key;
-- SELECT system_key, severity, observed_at
-- FROM vehicle.latest_system_states ORDER BY system_key;
-- SELECT task_type, label FROM vehicle.task_types ORDER BY task_type;
