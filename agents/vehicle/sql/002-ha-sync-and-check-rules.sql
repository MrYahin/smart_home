-- Apply after schema.sql. Operational vehicle data is entered separately.
BEGIN;

ALTER TABLE vehicle.registry ADD COLUMN IF NOT EXISTS vin text;

CREATE TABLE IF NOT EXISTS vehicle.insurance_policies (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_id bigint NOT NULL REFERENCES vehicle.registry (id),
    policy_type text NOT NULL CHECK (policy_type IN ('osago', 'kasko', 'other')),
    insurer text NOT NULL CHECK (btrim(insurer) <> ''),
    policy_number text,
    starts_on date,
    ends_on date NOT NULL,
    premium_amount numeric CHECK (premium_amount >= 0),
    currency text CHECK (currency ~ '^[A-Z]{3}$'),
    CHECK (starts_on IS NULL OR starts_on <= ends_on)
);

CREATE TABLE IF NOT EXISTS vehicle.ha_sync_entities (
    entity_id text PRIMARY KEY,
    name text NOT NULL,
    service text NOT NULL,
    format text NOT NULL,
    source text NOT NULL,
    enabled boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS vehicle.system_check_rules (
    vehicle_id bigint NOT NULL REFERENCES vehicle.registry (id),
    rule_key text NOT NULL,
    system_key text NOT NULL REFERENCES vehicle.system_types (system_key),
    title text NOT NULL,
    detail text,
    interval_months integer CHECK (interval_months > 0),
    interval_km bigint CHECK (interval_km > 0),
    source text NOT NULL,
    enabled boolean NOT NULL DEFAULT true,
    PRIMARY KEY (vehicle_id, rule_key),
    CHECK (interval_months IS NOT NULL OR interval_km IS NOT NULL)
);

COMMIT;
