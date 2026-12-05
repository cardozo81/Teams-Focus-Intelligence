CREATE TABLE ai_empty_lab (singleton INTEGER CHECK(singleton=1)) STRICT;
INSERT INTO ai_empty_lab SELECT 0 WHERE EXISTS(SELECT 1 FROM channel_instance)
 OR EXISTS(SELECT 1 FROM outlook_instance) OR EXISTS(SELECT 1 FROM cal_source);
DROP TABLE ai_empty_lab;

CREATE TABLE ai_configuration (
 fingerprint TEXT PRIMARY KEY CHECK(length(fingerprint)=64),
 activated_utc TEXT NOT NULL,
 metadata TEXT NOT NULL
) STRICT, WITHOUT ROWID;
CREATE TABLE ai_route (
 channel TEXT PRIMARY KEY CHECK(channel IN ('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')),
 task TEXT NOT NULL CHECK(task IN ('MessageSemantics','CalendarSemantics')),
 configuration TEXT NOT NULL REFERENCES ai_configuration(fingerprint)
) STRICT, WITHOUT ROWID;
CREATE TABLE ai_work (
 id INTEGER PRIMARY KEY,
 domain TEXT NOT NULL CHECK(domain IN ('Teams','Outlook','Calendar')),
 scope TEXT NOT NULL,
 subject TEXT NOT NULL,
 revision INTEGER NOT NULL CHECK(revision>0),
 channel TEXT NOT NULL CHECK(channel IN ('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')),
 task TEXT NOT NULL CHECK(task IN ('MessageSemantics','CalendarSemantics')),
 configuration TEXT NOT NULL REFERENCES ai_configuration(fingerprint),
 signal TEXT NOT NULL CHECK(signal IN ('ExplicitRequest','Direct','Informational','Individual','Meeting','Unknown')),
 baseline TEXT NOT NULL CHECK(baseline IN ('Demand','Informational','Individual','Coordination','Unknown')),
 state TEXT NOT NULL DEFAULT 'Pending' CHECK(state IN ('Pending','Reserved','Succeeded','Abstained','Unavailable','CredentialMissing',
 'CredentialInvalid','Timeout','TokenLimit','Budget','Quota','RateLimit','CircuitOpen','InvalidResponse','Cancelled','ConfigurationChanged','Interrupted')),
 run_id TEXT,
 profile TEXT,
 provider TEXT,
 model TEXT,
 effort TEXT,
 effective_effort TEXT,
 day TEXT,
 started_utc TEXT,
 finished_utc TEXT,
 estimated INTEGER NOT NULL DEFAULT 0 CHECK(estimated>=0),
 charged INTEGER NOT NULL DEFAULT 0 CHECK(charged BETWEEN 0 AND estimated),
 simulated_cost INTEGER CHECK(simulated_cost BETWEEN 0 AND estimated),
 input_tokens INTEGER NOT NULL DEFAULT 0 CHECK(input_tokens>=0),
 output_tokens INTEGER NOT NULL DEFAULT 0 CHECK(output_tokens>=0),
 latency_ms INTEGER CHECK(latency_ms>=0),
 value TEXT CHECK(value IN ('Demand','Informational','Individual','Coordination')),
 evidence TEXT CHECK(evidence='signal-1'),
 supports INTEGER CHECK(supports IN (0,1)),
 UNIQUE(domain,scope,subject,revision,task),
 CHECK((state='Succeeded' AND value IS NOT NULL AND evidence IS NOT NULL AND supports=1)
 OR (state<>'Succeeded' AND value IS NULL AND evidence IS NULL AND supports IS NULL))
) STRICT;
CREATE INDEX ai_work_queue ON ai_work(state,id);
CREATE INDEX ai_work_accounting ON ai_work(day,provider,started_utc);

CREATE TRIGGER ai_teams_revision AFTER INSERT ON derived
BEGIN
 INSERT INTO ai_work(domain,scope,subject,revision,channel,task,configuration,signal,baseline)
 SELECT 'Teams',r.instance,r.event,r.revision,a.channel,a.task,a.configuration,
  CASE WHEN r.text_status='Known' AND json_extract(NEW.analysis_json,'$.DemandSignal')='Yes' THEN 'ExplicitRequest'
       WHEN r.conversation_kind='Direct' AND r.text_status='Known' THEN 'Direct' ELSE 'Unknown' END,
  CASE WHEN NEW.category='OperationalDemand' THEN 'Demand'
       WHEN NEW.category IN ('Informational','Greeting') THEN 'Informational' ELSE 'Unknown' END
 FROM revision r
 JOIN observation o ON o.instance=r.instance AND o.seq=r.seq
 JOIN ai_route a ON a.channel='TeamsMessage'
 WHERE r.instance=NEW.instance AND r.event=NEW.event AND r.revision=NEW.revision
 AND r.kind<>'Deleted' AND r.applied=1 AND o.decision IN ('Accepted','Correction')
 AND (NEW.category IN ('Inconclusive','Mixed','OperationalDemand') OR NEW.category IS NULL);
END;

CREATE TRIGGER ai_outlook_revision AFTER INSERT ON outlook_observation WHEN NEW.disposition IN ('Accepted','Correction')
BEGIN
 INSERT INTO ai_work(domain,scope,subject,revision,channel,task,configuration,signal,baseline)
 SELECT 'Outlook',r.instance,r.message,r.revision,a.channel,a.task,a.configuration,
  CASE WHEN r.responsibility='ExplicitRequestEvidence' THEN 'ExplicitRequest' ELSE 'Unknown' END,
  CASE WHEN r.category='OperationalDemand' THEN 'Demand'
       WHEN r.category='Informational' THEN 'Informational' ELSE 'Unknown' END
 FROM outlook_revision r JOIN ai_route a ON a.channel='OutlookEmail'
 WHERE r.instance=NEW.instance AND r.message=NEW.message AND r.revision=NEW.revision
 AND r.kind<>'Deleted' AND r.meeting_notice='None' AND r.category IN ('Inconclusive','OperationalDemand');
END;

CREATE TRIGGER ai_calendar_revision AFTER INSERT ON cal_observation
 WHEN NEW.kind='Event' AND NEW.disposition IN ('Accepted','Correction')
BEGIN
 INSERT INTO ai_work(domain,scope,subject,revision,channel,task,configuration,signal,baseline)
 SELECT 'Calendar',r.calendar_key,r.occurrence,r.revision,a.channel,a.task,a.configuration,
  CASE WHEN r.modality='Individual' THEN 'Individual'
       WHEN r.modality IN ('Online','InPerson','Hybrid') AND r.role<>'Unknown' THEN 'Meeting' ELSE 'Unknown' END,
  CASE WHEN r.category IN ('Focus','Individual') THEN 'Individual'
       WHEN r.category<>'Inconclusive' THEN 'Coordination' ELSE 'Unknown' END
 FROM cal_revision r JOIN ai_route a ON a.channel=NEW.surface
 WHERE r.calendar_key=NEW.calendar_key AND r.occurrence=NEW.occurrence AND r.revision=NEW.revision
 AND r.kind IN ('Created','Updated') AND r.response<>'Declined' AND r.availability<>'Free' AND r.all_day=0
 AND NOT EXISTS(SELECT 1 FROM cal_observation o WHERE o.calendar_key=r.calendar_key AND o.occurrence=r.occurrence AND o.disposition='Conflict');
END;
