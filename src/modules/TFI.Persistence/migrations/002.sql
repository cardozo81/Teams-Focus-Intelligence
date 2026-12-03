CREATE TABLE database_identity (
    singleton INTEGER PRIMARY KEY CHECK(singleton=1),
    database_id TEXT NOT NULL CHECK(length(database_id)=32),
    provider TEXT NOT NULL CHECK(provider IN ('WindowsNative','Embedded'))
) STRICT;
CREATE TABLE contribution (
    instance TEXT NOT NULL, contribution TEXT NOT NULL, seq INTEGER NOT NULL,
    event TEXT NOT NULL, revision INTEGER NOT NULL, scope TEXT NOT NULL,
    bucket TEXT NOT NULL, detail_bucket TEXT NOT NULL, numerator INTEGER, denominator INTEGER, status TEXT NOT NULL,
    classification_method TEXT, active INTEGER NOT NULL CHECK(active IN (0,1)),
    PRIMARY KEY(instance,contribution),
    FOREIGN KEY(instance,seq) REFERENCES observation(instance,seq),
    FOREIGN KEY(instance,event,revision) REFERENCES revision(instance,event,revision)
) STRICT, WITHOUT ROWID;
CREATE INDEX contribution_current ON contribution(instance,event,revision) WHERE scope='Current' AND active=1;
CREATE TABLE accumulator (
    instance TEXT NOT NULL REFERENCES channel_instance(instance), bucket TEXT NOT NULL,
    first_utc TEXT NOT NULL, last_utc TEXT NOT NULL, metric TEXT NOT NULL, metric_version TEXT NOT NULL,
    scope TEXT NOT NULL, unit TEXT NOT NULL CHECK(unit IN ('Count','Ratio')),
    time_basis TEXT NOT NULL, zone TEXT NOT NULL,
    configuration TEXT NOT NULL, policy TEXT NOT NULL, profile TEXT NOT NULL, catalog TEXT NOT NULL,
    category TEXT, priority TEXT, group_id TEXT, metric_method TEXT, detail INTEGER NOT NULL CHECK(detail IN (0,1)),
    population INTEGER NOT NULL DEFAULT 0 CHECK(population >= 0),
    observed INTEGER NOT NULL DEFAULT 0 CHECK(observed >= 0),
    unknown INTEGER NOT NULL DEFAULT 0 CHECK(unknown >= 0),
    unavailable INTEGER NOT NULL DEFAULT 0 CHECK(unavailable >= 0),
    numerator INTEGER NOT NULL DEFAULT 0 CHECK(numerator >= 0),
    denominator INTEGER NOT NULL DEFAULT 0 CHECK(denominator >= 0),
    rules_only INTEGER NOT NULL DEFAULT 0 CHECK(rules_only >= 0),
    inconclusive INTEGER NOT NULL DEFAULT 0 CHECK(inconclusive >= 0),
    revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0),
    PRIMARY KEY(instance,bucket),
    FOREIGN KEY(instance,configuration) REFERENCES config_version(instance,configuration),
    CHECK(population = observed + unknown + unavailable)
) STRICT, WITHOUT ROWID;
CREATE INDEX accumulator_period ON accumulator(instance,first_utc,metric,bucket);
CREATE TABLE telemetry (
    id INTEGER PRIMARY KEY, instance TEXT REFERENCES channel_instance(instance),
    stage TEXT NOT NULL, status TEXT NOT NULL, at_utc TEXT NOT NULL, elapsed_ms INTEGER
) STRICT;
CREATE INDEX telemetry_time ON telemetry(at_utc,id);
CREATE TABLE human_feedback (
    instance TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('Confirm','Contest')),
    observed_utc TEXT NOT NULL,
    PRIMARY KEY(instance,event,revision,observed_utc),
    FOREIGN KEY(instance,event,revision) REFERENCES revision(instance,event,revision)
) STRICT, WITHOUT ROWID;
