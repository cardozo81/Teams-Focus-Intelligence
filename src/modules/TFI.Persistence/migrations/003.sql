-- Extensão opt-in exclusiva de laboratório multicanal novo; não reinterpretar eventos Teams.
CREATE TABLE outlook_instance (
    instance TEXT PRIMARY KEY COLLATE BINARY, fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
    initial_utc TEXT, position INTEGER NOT NULL DEFAULT 0 CHECK(position>=0),
    confirmed INTEGER NOT NULL DEFAULT 0 CHECK(confirmed>=0), generation INTEGER NOT NULL DEFAULT 0 CHECK(generation>=0),
    availability TEXT NOT NULL DEFAULT 'Unknown' CHECK(availability IN ('Unknown','Available','Unavailable'))
) STRICT, WITHOUT ROWID;
CREATE TRIGGER outlook_identity_guard BEFORE INSERT ON outlook_instance
WHEN EXISTS(SELECT 1 FROM channel_instance WHERE lower(instance)=lower(NEW.instance))
 OR EXISTS(SELECT 1 FROM outlook_instance WHERE lower(instance)=lower(NEW.instance) AND instance<>NEW.instance)
BEGIN SELECT RAISE(ABORT,'TFI_OUT_IDENTITY'); END;
CREATE TRIGGER teams_identity_guard BEFORE INSERT ON channel_instance
WHEN EXISTS(SELECT 1 FROM outlook_instance WHERE lower(instance)=lower(NEW.instance))
BEGIN SELECT RAISE(ABORT,'TFI_OUT_IDENTITY'); END;
CREATE TABLE outlook_revision (
    instance TEXT NOT NULL REFERENCES outlook_instance(instance), message TEXT NOT NULL,
    revision INTEGER NOT NULL CHECK(revision>0), fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
    kind TEXT NOT NULL CHECK(kind IN ('Created','Edited','Moved','Deleted')),
    business_day TEXT NOT NULL, direction TEXT NOT NULL, folder TEXT NOT NULL, involvement TEXT NOT NULL,
    party_scope TEXT NOT NULL, category TEXT NOT NULL, priority TEXT NOT NULL, attention TEXT NOT NULL,
    meeting_notice TEXT NOT NULL, method TEXT NOT NULL CHECK(method='outlook-rules-1.0'),
    PRIMARY KEY(instance,message,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE outlook_delivery (
    instance TEXT NOT NULL, delivery TEXT NOT NULL, message TEXT NOT NULL, revision INTEGER NOT NULL,
    PRIMARY KEY(instance,delivery),
    FOREIGN KEY(instance,message,revision) REFERENCES outlook_revision(instance,message,revision)
) STRICT, WITHOUT ROWID;
CREATE TABLE outlook_observation (
    instance TEXT NOT NULL REFERENCES outlook_instance(instance), seq INTEGER NOT NULL CHECK(seq>0),
    delivery TEXT NOT NULL, message TEXT NOT NULL, revision INTEGER NOT NULL, business_day TEXT NOT NULL,
    disposition TEXT NOT NULL CHECK(disposition IN ('Accepted','Correction','Duplicate','Replay','LateRevision','OrphanRevision')),
    PRIMARY KEY(instance,seq),
    FOREIGN KEY(instance,delivery) REFERENCES outlook_delivery(instance,delivery),
    FOREIGN KEY(instance,message,revision) REFERENCES outlook_revision(instance,message,revision)
) STRICT, WITHOUT ROWID;
CREATE INDEX outlook_revision_period ON outlook_revision(instance,business_day);
