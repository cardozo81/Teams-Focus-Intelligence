-- Agenda sintética: extensão aditiva, criada apenas em laboratório novo schema 5.
CREATE TABLE cal_source (
 source TEXT PRIMARY KEY COLLATE BINARY, calendar_key TEXT NOT NULL,
 fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
 classification_fingerprint TEXT NOT NULL CHECK(length(classification_fingerprint)=64),
 initial_utc TEXT, position INTEGER NOT NULL DEFAULT 0 CHECK(position>=0),
 confirmed INTEGER NOT NULL DEFAULT 0 CHECK(confirmed>=0),
 generation INTEGER NOT NULL DEFAULT 0 CHECK(generation>=0),
 availability TEXT NOT NULL DEFAULT 'Unknown' CHECK(availability IN ('Unknown','Available','Unavailable'))
) STRICT, WITHOUT ROWID;
CREATE TABLE cal_revision (
 calendar_key TEXT NOT NULL, occurrence TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision>0),
 fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64), series_key TEXT, event_key TEXT NOT NULL,
 kind TEXT NOT NULL CHECK(kind IN ('Created','Updated','Cancelled','Deleted')),
 start_utc TEXT NOT NULL, end_utc TEXT NOT NULL CHECK(end_utc>start_utc),
 observed_utc TEXT NOT NULL, original_zone TEXT NOT NULL,
 all_day INTEGER NOT NULL CHECK(all_day IN (0,1)),
 exception_flag INTEGER NOT NULL CHECK(exception_flag IN (0,1)),
 category TEXT NOT NULL, modality TEXT NOT NULL, availability TEXT NOT NULL, response TEXT NOT NULL,
 role TEXT NOT NULL, organizer_scope TEXT NOT NULL, participant_scope TEXT NOT NULL,
 required_count INTEGER CHECK(required_count>=0), optional_count INTEGER CHECK(optional_count>=0),
 change_kind TEXT NOT NULL, attention TEXT NOT NULL, config_fingerprint TEXT NOT NULL CHECK(length(config_fingerprint)=64), method TEXT NOT NULL CHECK(method='calendar-rules-1.0'),
 PRIMARY KEY(calendar_key,occurrence,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE cal_delivery (
 source TEXT NOT NULL REFERENCES cal_source(source), delivery TEXT NOT NULL,
 fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
 PRIMARY KEY(source,delivery)
) STRICT, WITHOUT ROWID;
CREATE TABLE cal_observation (
 source TEXT NOT NULL, seq INTEGER NOT NULL CHECK(seq>0), delivery TEXT NOT NULL,
 observed_utc TEXT NOT NULL, surface TEXT NOT NULL, kind TEXT NOT NULL CHECK(kind IN ('Event','Notice')),
 disposition TEXT NOT NULL CHECK(disposition IN ('Accepted','Correction','LateRevision','OrphanRevision','Duplicate','Replay','Conflict','Notice')),
 calendar_key TEXT, occurrence TEXT, revision INTEGER,
 PRIMARY KEY(source,seq),
 FOREIGN KEY(source,delivery) REFERENCES cal_delivery(source,delivery),
 FOREIGN KEY(calendar_key,occurrence,revision) REFERENCES cal_revision(calendar_key,occurrence,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE cal_notice (
 source TEXT NOT NULL, delivery TEXT NOT NULL, nature TEXT NOT NULL, direction TEXT NOT NULL,
 role TEXT NOT NULL, priority TEXT NOT NULL, attention TEXT NOT NULL, observed_utc TEXT NOT NULL,
 PRIMARY KEY(source,delivery), FOREIGN KEY(source,delivery) REFERENCES cal_delivery(source,delivery)
) STRICT, WITHOUT ROWID;
CREATE TABLE cal_relation (
 source TEXT NOT NULL, delivery TEXT NOT NULL, candidate INTEGER NOT NULL,
 calendar_key TEXT NOT NULL, occurrence TEXT NOT NULL,
 evidence TEXT NOT NULL CHECK(evidence IN ('Stable','Contextual','Contradictory','Unknown')),
 method TEXT NOT NULL CHECK(method='calendar-relation-1.0'),
 PRIMARY KEY(source,delivery,candidate),
 FOREIGN KEY(source,delivery) REFERENCES cal_notice(source,delivery)
) STRICT, WITHOUT ROWID;
CREATE INDEX cal_revision_period ON cal_revision(calendar_key,start_utc,end_utc);
CREATE INDEX cal_observation_identity ON cal_observation(calendar_key,occurrence,revision);
