BEGIN;

CREATE SCHEMA IF NOT EXISTS plants;

CREATE TABLE IF NOT EXISTS plants.registry (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL CHECK (btrim(name) <> ''),
    species text,
    location text,
    planted_on date,
    care_notes text,
    created_at timestamptz NOT NULL DEFAULT now(),
    archived_at timestamptz,
    ha_entity_id text,
    CHECK (archived_at IS NULL OR archived_at >= created_at)
);

ALTER TABLE plants.registry ADD COLUMN IF NOT EXISTS ha_entity_id text;

CREATE UNIQUE INDEX IF NOT EXISTS registry_ha_entity_id_idx
    ON plants.registry (ha_entity_id)
    WHERE archived_at IS NULL AND ha_entity_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS plants.growing_summary (
    plant_id bigint NOT NULL REFERENCES plants.registry (id),
    metric text NOT NULL CHECK (btrim(metric) <> ''),
    unit text NOT NULL CHECK (btrim(unit) <> ''),
    period_start timestamptz NOT NULL,
    period_end timestamptz NOT NULL,
    sample_count integer NOT NULL CHECK (sample_count > 0),
    min_value numeric NOT NULL,
    avg_value numeric NOT NULL,
    max_value numeric NOT NULL,
    calculated_at timestamptz NOT NULL DEFAULT now(),
    summary_day date,
    CHECK (period_end > period_start),
    CHECK (min_value <= avg_value AND avg_value <= max_value)
);

ALTER TABLE plants.growing_summary ADD COLUMN IF NOT EXISTS summary_day date;

CREATE UNIQUE INDEX IF NOT EXISTS growing_summary_plant_metric_day_uidx
    ON plants.growing_summary (plant_id, metric, summary_day)
    NULLS NOT DISTINCT;

-- Existing rolling summaries keep a NULL summary_day. Switch the old n8n writer
-- to ON CONFLICT (plant_id, metric, summary_day) before applying this migration.
DO $migration$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_constraint
        WHERE conrelid = 'plants.growing_summary'::regclass
          AND conname = 'growing_summary_pkey'
          AND pg_catalog.pg_get_constraintdef(oid) = 'PRIMARY KEY (plant_id, metric)'
    ) THEN
        ALTER TABLE plants.growing_summary DROP CONSTRAINT growing_summary_pkey;
    END IF;
END;
$migration$;

CREATE TABLE IF NOT EXISTS plants.species_profiles (
    species text PRIMARY KEY,
    common_name text NOT NULL,
    growing_conditions jsonb NOT NULL,
    source_urls text[] NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS plants.observations (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plant_id bigint NOT NULL REFERENCES plants.registry (id),
    observed_at timestamptz NOT NULL,
    source text NOT NULL CHECK (source IN ('max_photo', 'manual')),
    source_message_id text,
    photo_ref text,
    summary text NOT NULL CHECK (btrim(summary) <> ''),
    visible_signs jsonb NOT NULL DEFAULT '[]'::jsonb
        CHECK (jsonb_typeof(visible_signs) = 'array'),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS observations_plant_time_idx
    ON plants.observations (plant_id, observed_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS observations_max_message_idx
    ON plants.observations (plant_id, source_message_id)
    WHERE source = 'max_photo' AND source_message_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS observations_manual_message_idx
    ON plants.observations (plant_id, source_message_id)
    WHERE source = 'manual' AND source_message_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS plants.care_events (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plant_id bigint NOT NULL REFERENCES plants.registry (id),
    performed_at timestamptz NOT NULL,
    event_type text NOT NULL CHECK (event_type IN ('fertilizing', 'treatment')),
    product_name text,
    dose_amount numeric CHECK (dose_amount > 0),
    dose_unit text,
    notes text,
    max_message_id text,
    created_at timestamptz NOT NULL DEFAULT now(),
    CHECK ((dose_amount IS NULL) = (dose_unit IS NULL))
);

ALTER TABLE plants.care_events ADD COLUMN IF NOT EXISTS max_message_id text;

CREATE INDEX IF NOT EXISTS care_events_plant_time_idx
    ON plants.care_events (plant_id, performed_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS care_events_plant_max_message_idx
    ON plants.care_events (plant_id, max_message_id)
    WHERE max_message_id IS NOT NULL;

COMMIT;
