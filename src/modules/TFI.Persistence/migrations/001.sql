CREATE TABLE schema_migration (
    version INTEGER PRIMARY KEY,
    sha256 TEXT NOT NULL CHECK(length(sha256) = 64),
    applied_utc TEXT NOT NULL
) STRICT;
CREATE TABLE channel_instance (
    instance TEXT PRIMARY KEY COLLATE BINARY,
    channel TEXT NOT NULL CHECK(channel = 'Teams'),
    mode TEXT NOT NULL CHECK(mode = 'Synthetic'),
    adapter TEXT NOT NULL,
    adapter_version TEXT NOT NULL,
    surface TEXT NOT NULL CHECK(surface = 'Synthetic'),
    initial_cursor TEXT NOT NULL,
    initial_utc TEXT,
    cursor TEXT NOT NULL,
    generation INTEGER NOT NULL DEFAULT 0 CHECK(generation >= 0),
    confirmed INTEGER NOT NULL DEFAULT 0 CHECK(confirmed >= 0),
    projected INTEGER NOT NULL DEFAULT 0 CHECK(projected BETWEEN 0 AND confirmed),
    coverage TEXT NOT NULL DEFAULT 'Unknown',
    availability TEXT NOT NULL DEFAULT 'Unknown'
) STRICT, WITHOUT ROWID;
CREATE TABLE config_version (
    instance TEXT NOT NULL REFERENCES channel_instance(instance),
    configuration TEXT NOT NULL, policy TEXT NOT NULL, profile TEXT NOT NULL,
    dictionary_digest TEXT NOT NULL, rule_digest TEXT NOT NULL, zone TEXT NOT NULL,
    valid_from TEXT NOT NULL, valid_until TEXT, catalog TEXT NOT NULL,
    PRIMARY KEY(instance,configuration)
) STRICT, WITHOUT ROWID;
CREATE TABLE logical_event (
    instance TEXT NOT NULL REFERENCES channel_instance(instance),
    event TEXT NOT NULL, head INTEGER, group_id TEXT, direction TEXT, conversation_kind TEXT,
    PRIMARY KEY(instance,event),
    FOREIGN KEY(instance,event,head) REFERENCES revision(instance,event,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE revision (
    instance TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision > 0),
    seq INTEGER NOT NULL CHECK(seq > 0), fingerprint TEXT NOT NULL CHECK(length(fingerprint) = 64),
    kind TEXT NOT NULL CHECK(kind IN ('Created','Edited','Deleted')),
    conversation TEXT, direction TEXT NOT NULL, conversation_kind TEXT NOT NULL,
    configuration TEXT NOT NULL, applied INTEGER NOT NULL CHECK(applied IN (0,1)),
    occurred_utc TEXT, text_status TEXT NOT NULL,
    PRIMARY KEY(instance,event,revision),
    UNIQUE(instance,seq),
    FOREIGN KEY(instance,event) REFERENCES logical_event(instance,event),
    FOREIGN KEY(instance,configuration) REFERENCES config_version(instance,configuration)
) STRICT, WITHOUT ROWID;
CREATE TABLE delivery (
    instance TEXT NOT NULL, delivery TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL,
    seq INTEGER NOT NULL CHECK(seq > 0),
    PRIMARY KEY(instance,delivery),
    UNIQUE(instance,seq),
    FOREIGN KEY(instance,event,revision) REFERENCES revision(instance,event,revision)
) STRICT, WITHOUT ROWID;
CREATE INDEX delivery_revision ON delivery(instance,event,revision,seq);
CREATE TABLE observation (
    instance TEXT NOT NULL REFERENCES channel_instance(instance), seq INTEGER NOT NULL CHECK(seq > 0),
    delivery TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL,
    configuration TEXT NOT NULL, coverage TEXT NOT NULL, observed_utc TEXT NOT NULL, processed_utc TEXT NOT NULL,
    decision TEXT NOT NULL CHECK(decision IN ('Accepted','Correction','Duplicate','Inconclusive','Rejected')),
    reason TEXT NOT NULL,
    PRIMARY KEY(instance,seq),
    FOREIGN KEY(instance,configuration) REFERENCES config_version(instance,configuration)
) STRICT, WITHOUT ROWID;
CREATE TABLE derived (
    instance TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL,
    analysis_state TEXT NOT NULL, analysis_json TEXT CHECK(analysis_json IS NULL OR json_valid(analysis_json)), category TEXT, priority TEXT,
    classification_method TEXT, classification_version TEXT, ai_status TEXT NOT NULL CHECK(ai_status = 'Disabled'),
    attention_json TEXT NOT NULL CHECK(json_valid(attention_json)),
    conversation TEXT,
    PRIMARY KEY(instance,event,revision),
    FOREIGN KEY(instance,event,revision) REFERENCES revision(instance,event,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE simulated_alert (
    instance TEXT NOT NULL, event TEXT NOT NULL, revision INTEGER NOT NULL,
    state TEXT NOT NULL DEFAULT 'Simulated' CHECK(state = 'Simulated'),
    PRIMARY KEY(instance,event,revision),
    FOREIGN KEY(instance,event,revision) REFERENCES derived(instance,event,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE projection_work (
    instance TEXT NOT NULL, seq INTEGER NOT NULL, committed_utc TEXT NOT NULL,
    envelope TEXT NOT NULL CHECK(json_valid(envelope)),
    PRIMARY KEY(instance,seq),
    FOREIGN KEY(instance,seq) REFERENCES observation(instance,seq)
) STRICT, WITHOUT ROWID;
CREATE TABLE cursor_transition (
    instance TEXT NOT NULL REFERENCES channel_instance(instance), generation INTEGER NOT NULL,
    previous_cursor TEXT NOT NULL, next_cursor TEXT NOT NULL,
    confirmed INTEGER NOT NULL, at_utc TEXT NOT NULL, source_state TEXT NOT NULL,
    PRIMARY KEY(instance,generation), UNIQUE(instance,next_cursor)
) STRICT, WITHOUT ROWID;
PRAGMA application_id = 1413892402;
