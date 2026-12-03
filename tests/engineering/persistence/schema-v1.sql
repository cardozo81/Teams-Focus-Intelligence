-- TFI-PERSIST-01: esquema exclusivamente sintético, versão 1.
-- Identidades por instância; comparação BINARY para igualdade ordinal.
CREATE TABLE channel_instance (
 instance TEXT COLLATE BINARY PRIMARY KEY,
 channel TEXT NOT NULL CHECK(channel='Teams' OR channel='Synthetic'),
 mode TEXT NOT NULL CHECK(mode='Synthetic'),
 adapter TEXT NOT NULL,
 adapter_version TEXT NOT NULL,
 surface TEXT NOT NULL
) STRICT;
CREATE TABLE channel_cursor (
 instance TEXT COLLATE BINARY PRIMARY KEY REFERENCES channel_instance(instance),
 confirmed_seq INTEGER NOT NULL CHECK(confirmed_seq>=0)
) STRICT;
CREATE TABLE projection_cursor (
 instance TEXT COLLATE BINARY PRIMARY KEY REFERENCES channel_instance(instance),
 projected_seq INTEGER NOT NULL CHECK(projected_seq>=0)
) STRICT;
CREATE TABLE logical_event (
 instance TEXT COLLATE BINARY NOT NULL REFERENCES channel_instance(instance),
 event_id TEXT COLLATE BINARY NOT NULL,
 PRIMARY KEY(instance,event_id)
) STRICT;
CREATE TABLE event_revision (
 instance TEXT COLLATE BINARY NOT NULL,
 event_id TEXT COLLATE BINARY NOT NULL,
 revision INTEGER NOT NULL CHECK(revision>0),
 action TEXT NOT NULL CHECK(action IN ('Replace','Retract','None')),
 group_id TEXT COLLATE BINARY NOT NULL,
 config_version TEXT COLLATE BINARY NOT NULL,
 period_utc TEXT NOT NULL,
 value_status TEXT NOT NULL CHECK(value_status IN ('Observed','Unknown','Unavailable')),
 greeting INTEGER CHECK(greeting IN (0,1)),
 alert INTEGER NOT NULL CHECK(alert IN (0,1)),
 CHECK((value_status='Observed' AND greeting IS NOT NULL) OR (value_status<>'Observed' AND greeting IS NULL)),
 CHECK(action='Replace' OR (alert=0 AND value_status<>'Observed')),
 PRIMARY KEY(instance,event_id,revision),
 FOREIGN KEY(instance,event_id) REFERENCES logical_event(instance,event_id)
) STRICT;
CREATE TABLE event_head (
 instance TEXT COLLATE BINARY NOT NULL,
 event_id TEXT COLLATE BINARY NOT NULL,
 revision INTEGER NOT NULL,
 tombstone INTEGER NOT NULL CHECK(tombstone IN (0,1)),
 PRIMARY KEY(instance,event_id),
 FOREIGN KEY(instance,event_id,revision) REFERENCES event_revision(instance,event_id,revision)
) STRICT;
CREATE TABLE delivery (
 instance TEXT COLLATE BINARY NOT NULL,
 delivery_id TEXT COLLATE BINARY NOT NULL,
 event_id TEXT COLLATE BINARY NOT NULL,
 revision INTEGER NOT NULL,
 digest TEXT COLLATE BINARY NOT NULL,
 action TEXT NOT NULL CHECK(action IN ('Replace','Retract','None')),
 group_id TEXT COLLATE BINARY NOT NULL,
 config_version TEXT COLLATE BINARY NOT NULL,
 period_utc TEXT NOT NULL,
 PRIMARY KEY(instance,delivery_id),
 FOREIGN KEY(instance,event_id,revision) REFERENCES event_revision(instance,event_id,revision)
) STRICT;
CREATE TABLE attention_outbox (
 instance TEXT COLLATE BINARY NOT NULL,
 event_id TEXT COLLATE BINARY NOT NULL,
 revision INTEGER NOT NULL,
 state TEXT NOT NULL CHECK(state='SimulatedPending'),
 PRIMARY KEY(instance,event_id,revision),
 FOREIGN KEY(instance,event_id,revision) REFERENCES event_revision(instance,event_id,revision)
) STRICT;
-- Cada observação (inclusive replay) é trabalho durável para a projeção.
CREATE TABLE projection_work (
 instance TEXT COLLATE BINARY NOT NULL,
 seq INTEGER NOT NULL CHECK(seq>0),
 delivery_id TEXT COLLATE BINARY NOT NULL,
 new_delivery INTEGER NOT NULL CHECK(new_delivery IN (0,1)),
 PRIMARY KEY(instance,seq),
 FOREIGN KEY(instance,delivery_id) REFERENCES delivery(instance,delivery_id)
) STRICT;
CREATE TABLE metric_contribution (
 instance TEXT COLLATE BINARY NOT NULL,
 event_id TEXT COLLATE BINARY NOT NULL,
 revision INTEGER NOT NULL,
 group_id TEXT COLLATE BINARY NOT NULL,
 config_version TEXT COLLATE BINARY NOT NULL,
 period_utc TEXT NOT NULL,
 value_status TEXT NOT NULL CHECK(value_status IN ('Observed','Unknown','Unavailable')),
 greeting INTEGER CHECK(greeting IN (0,1)),
 alert INTEGER NOT NULL CHECK(alert IN (0,1)),
 CHECK((value_status='Observed' AND greeting IS NOT NULL) OR (value_status<>'Observed' AND greeting IS NULL)),
 PRIMARY KEY(instance,event_id),
 FOREIGN KEY(instance,event_id,revision) REFERENCES event_revision(instance,event_id,revision)
) STRICT;
CREATE TABLE consolidated_metric (
 instance TEXT COLLATE BINARY NOT NULL REFERENCES channel_instance(instance),
 group_id TEXT COLLATE BINARY NOT NULL,
 config_version TEXT COLLATE BINARY NOT NULL,
 period_utc TEXT NOT NULL,
 deliveries INTEGER NOT NULL CHECK(deliveries>=0),
 current_count INTEGER NOT NULL CHECK(current_count>=0),
 observed INTEGER NOT NULL CHECK(observed>=0),
 unknown_count INTEGER NOT NULL CHECK(unknown_count>=0),
 unavailable INTEGER NOT NULL CHECK(unavailable>=0),
 greetings INTEGER NOT NULL CHECK(greetings>=0 AND greetings<=observed),
 alerts INTEGER NOT NULL CHECK(alerts>=0 AND alerts<=current_count),
 CHECK(current_count=observed+unknown_count+unavailable),
 PRIMARY KEY(instance,group_id,config_version,period_utc)
) STRICT;
CREATE VIEW projection_snapshot AS
SELECT m.*,p.projected_seq,c.confirmed_seq,
 c.confirmed_seq-p.projected_seq AS pending_observations,
 CASE WHEN m.observed=0 THEN NULL ELSE CAST(m.greetings AS REAL)/m.observed END AS greeting_rate,
 'Unknown' AS coverage_status
FROM consolidated_metric m JOIN projection_cursor p USING(instance)
JOIN channel_cursor c USING(instance);
PRAGMA user_version=1;
