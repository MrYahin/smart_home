INSERT INTO plants.species_profiles (
    species, common_name, growing_conditions, source_urls
)
VALUES (
    'Citrus japonica',
    'Кумкват',
    '{
      "light": {
        "direct_sun_min_hours_per_day": 6,
        "winter_note": "Предпочтительно южное окно"
      },
      "air_temperature_c": {
        "day_range": [18, 24],
        "night_range": [13, 18],
        "cool_overwintering_min_reference": 7
      },
      "air_humidity": {
        "target_relative_percent": 50
      },
      "watering": {
        "soil_check_depth_cm": 5,
        "rule": "Поливать, когда грунт на глубине проверки сухой. Слить воду из поддона. Зимой поливать реже.",
        "sensor_threshold_percent": null
      },
      "substrate": "Хорошо дренируемая смесь для цитрусовых, горшок с дренажным отверстием",
      "fertilizing": "В период активного роста по инструкции удобрения"
    }'::jsonb,
    ARRAY[
        'https://www.rhs.org.uk/plants/83394/citrus-japonica-f/details',
        'https://www.rhs.org.uk/fruit/citrus/grow-your-own',
        'https://www.extension.umd.edu/resource/growing-dwarf-citrus'
    ]
)
ON CONFLICT (species) DO NOTHING;
