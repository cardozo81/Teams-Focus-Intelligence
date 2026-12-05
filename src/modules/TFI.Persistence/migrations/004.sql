-- Schema 4 criado somente em laboratório semântico novo; nenhuma migração de banco existente.
-- As tabelas 003 estão vazias dentro da transação de criação. Não executar isoladamente.
CREATE TEMP TABLE tfi_semantic_empty_guard (n INTEGER NOT NULL CHECK(n=0)) STRICT;
INSERT INTO tfi_semantic_empty_guard
SELECT (SELECT count(*) FROM channel_instance)+(SELECT count(*) FROM outlook_instance)+
       (SELECT count(*) FROM outlook_revision)+(SELECT count(*) FROM outlook_delivery)+(SELECT count(*) FROM outlook_observation);
DROP TABLE temp.tfi_semantic_empty_guard;
DROP TABLE outlook_observation;
DROP TABLE outlook_delivery;
DROP TABLE outlook_revision;
CREATE TABLE outlook_revision (
    instance TEXT NOT NULL REFERENCES outlook_instance(instance), message TEXT NOT NULL,
    revision INTEGER NOT NULL CHECK(revision>0), fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
    kind TEXT NOT NULL CHECK(kind IN ('Created','Edited','Moved','Deleted')),
    business_day TEXT NOT NULL, direction TEXT NOT NULL, folder TEXT NOT NULL, involvement TEXT NOT NULL,
    party_scope TEXT NOT NULL, category TEXT NOT NULL, priority TEXT NOT NULL, attention TEXT NOT NULL,
    meeting_notice TEXT NOT NULL, method TEXT NOT NULL CHECK(method IN ('outlook-rules-1.0','outlook-rules-2.0')),
    config_fingerprint TEXT NOT NULL CHECK(length(config_fingerprint)=64 AND config_fingerprint NOT GLOB '*[^0-9a-f]*'),
    reason TEXT NOT NULL CHECK(reason IN ('Legacy','Deleted','TextUnknown','RecipientUnknown','SeparationUncertain','Automation','MeetingNotice','Sent','CopyOnly','Greeting','NegationOrAmbiguity','MultipleRecipients','DeadlineUncertain','ExplicitRequest','NoRequest')),
    responsibility TEXT NOT NULL CHECK(responsibility IN ('NotEvaluated','NotEstablished','ExplicitRequestEvidence')),
    deadline_local TEXT, deadline_precision TEXT NOT NULL CHECK(deadline_precision IN ('None','Date','Minute')),
    response_link TEXT NOT NULL CHECK(response_link IN ('NotEvaluated','None','Unverified','Verified')),
    response_parent TEXT, response_parent_revision INTEGER, response_seconds INTEGER CHECK(response_seconds>0),
    occurred_utc TEXT NOT NULL, occurred_day TEXT NOT NULL CHECK(length(occurred_day)=10),
    occurred_week TEXT NOT NULL CHECK(length(occurred_week)=10), occurred_hour INTEGER NOT NULL CHECK(occurred_hour BETWEEN 0 AND 23),
    CHECK((deadline_precision='None' AND deadline_local IS NULL) OR
          (deadline_precision='Date' AND deadline_local IS NOT NULL AND length(deadline_local)=10) OR
          (deadline_precision='Minute' AND deadline_local IS NOT NULL AND length(deadline_local)=16)),
    CHECK((response_link='Verified' AND response_parent IS NOT NULL AND response_parent_revision IS NOT NULL AND response_seconds IS NOT NULL) OR
          (response_link<>'Verified' AND response_parent IS NULL AND response_parent_revision IS NULL AND response_seconds IS NULL)),
    CHECK(method<>'outlook-rules-1.0' OR (reason='Legacy' AND responsibility='NotEvaluated' AND deadline_precision='None' AND response_link='NotEvaluated')),
    PRIMARY KEY(instance,message,revision),
    FOREIGN KEY(instance,response_parent,response_parent_revision) REFERENCES outlook_revision(instance,message,revision)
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
CREATE INDEX outlook_revision_lineage ON outlook_revision(instance,method,config_fingerprint,occurred_day);
