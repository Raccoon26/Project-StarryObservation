PRAGMA application_id=1398031171;
CREATE TABLE source (
    id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, origin TEXT NOT NULL,
    version TEXT NOT NULL, license TEXT NOT NULL, attribution TEXT NOT NULL
);
CREATE TABLE object (
    id TEXT PRIMARY KEY NOT NULL CHECK(length(id) BETWEEN 1 AND 96),
    kind TEXT NOT NULL CHECK(kind IN (
        'star','deepSky','constellation','sun','moon','planet','naturalSatellite',
        'meteorShower','comet','minorPlanet','artificialSatellite','phenomenon'
    )),
    source_id TEXT NOT NULL REFERENCES source(id)
);
CREATE INDEX object_kind_id ON object(kind, id);
CREATE TABLE astrometry (
    object_id TEXT PRIMARY KEY NOT NULL REFERENCES object(id),
    frame TEXT, epoch TEXT,
    ra_degrees REAL CHECK(ra_degrees >= 0 AND ra_degrees < 360),
    dec_degrees REAL CHECK(dec_degrees BETWEEN -90 AND 90),
    proper_motion_ra_mas_year REAL, proper_motion_dec_mas_year REAL,
    parallax_mas REAL, distance REAL CHECK(distance >= 0), distance_unit TEXT,
    distance_uncertainty REAL CHECK(distance_uncertainty >= 0),
    visual_magnitude REAL, photometric_band TEXT, absolute_magnitude REAL,
    angular_major_arcseconds REAL CHECK(angular_major_arcseconds >= 0),
    angular_minor_arcseconds REAL CHECK(angular_minor_arcseconds >= 0),
    physical_major_size REAL CHECK(physical_major_size >= 0), physical_size_unit TEXT,
    CHECK((ra_degrees IS NULL) = (dec_degrees IS NULL)),
    CHECK(ra_degrees IS NULL OR (frame IS NOT NULL AND epoch IS NOT NULL)),
    CHECK((distance IS NULL) = (distance_unit IS NULL)),
    CHECK(distance_uncertainty IS NULL OR distance IS NOT NULL),
    CHECK((physical_major_size IS NULL) = (physical_size_unit IS NULL))
);
CREATE INDEX astrometry_ra_dec ON astrometry(ra_degrees, object_id, dec_degrees);
CREATE INDEX astrometry_magnitude ON astrometry(visual_magnitude, object_id);
CREATE TABLE moving_model (
    object_id TEXT NOT NULL REFERENCES object(id), model TEXT NOT NULL,
    model_reference TEXT NOT NULL, frame TEXT, epoch TEXT, time_scale TEXT,
    valid_from_utc REAL, valid_until_utc REAL, source_id TEXT NOT NULL REFERENCES source(id),
    PRIMARY KEY(object_id, model, source_id),
    CHECK(valid_from_utc IS NULL OR valid_until_utc IS NULL OR valid_from_utc <= valid_until_utc)
);
CREATE TABLE field_provenance (
    object_id TEXT NOT NULL REFERENCES object(id), field TEXT NOT NULL,
    source_id TEXT NOT NULL REFERENCES source(id), source_record TEXT NOT NULL,
    method TEXT, uncertainty_note TEXT,
    PRIMARY KEY(object_id, field, source_id, source_record)
);
-- Unresolved claims preserve collision evidence and never assign identity.
CREATE TABLE identifier_claim (
    namespace TEXT NOT NULL, normalized TEXT NOT NULL, original TEXT NOT NULL,
    object_id TEXT NOT NULL REFERENCES object(id), source_id TEXT NOT NULL REFERENCES source(id),
    review TEXT NOT NULL CHECK(review IN ('unresolved','verified','rejected')),
    evidence TEXT NOT NULL,
    PRIMARY KEY(namespace, normalized, object_id, source_id)
);
CREATE TABLE identifier_resolution (
    namespace TEXT NOT NULL, normalized TEXT NOT NULL,
    status TEXT NOT NULL CHECK(status IN ('resolved','ambiguous')),
    object_id TEXT, source_id TEXT, evidence TEXT NOT NULL,
    PRIMARY KEY(namespace, normalized),
    FOREIGN KEY(namespace, normalized, object_id, source_id)
        REFERENCES identifier_claim(namespace, normalized, object_id, source_id),
    CHECK((status = 'resolved' AND object_id IS NOT NULL AND source_id IS NOT NULL)
        OR (status = 'ambiguous' AND object_id IS NULL AND source_id IS NULL))
);
-- Derived lookup index. Older v1 files are still readable without it.
CREATE INDEX identifier_resolution_object ON identifier_resolution(object_id, namespace, normalized)
    WHERE status='resolved';
CREATE TABLE locale (
    id TEXT PRIMARY KEY NOT NULL CHECK(length(id) BETWEEN 2 AND 32)
);
CREATE TABLE localized_text (
    object_id TEXT NOT NULL REFERENCES object(id), locale_id TEXT NOT NULL REFERENCES locale(id),
    common_name TEXT, local_name TEXT, beginner TEXT, expert TEXT,
    translation_review TEXT NOT NULL CHECK(translation_review IN
        ('MISSING','DRAFT','AUTOMATED_VALIDATED','REVIEW_PENDING','REVIEWED')),
    scientific_review TEXT NOT NULL CHECK(scientific_review IN
        ('MISSING','DRAFT','AUTOMATED_VALIDATED','REVIEW_PENDING','REVIEWED')),
    original_version TEXT NOT NULL, source_id TEXT NOT NULL REFERENCES source(id), citation TEXT,
    PRIMARY KEY(object_id, locale_id)
);
CREATE INDEX localized_locale_name ON localized_text(locale_id, common_name, object_id);
CREATE TABLE alias (
    locale_id TEXT NOT NULL REFERENCES locale(id), search_key TEXT NOT NULL,
    object_id TEXT NOT NULL REFERENCES object(id), spelling TEXT NOT NULL,
    source_id TEXT NOT NULL REFERENCES source(id),
    review TEXT NOT NULL CHECK(review IN ('MISSING','DRAFT','AUTOMATED_VALIDATED','REVIEW_PENDING','REVIEWED')),
    PRIMARY KEY(locale_id, search_key, object_id, spelling)
) WITHOUT ROWID;
PRAGMA user_version=1;
