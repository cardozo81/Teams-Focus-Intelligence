-- One snapshot of applied revisions. Never select message text, participants, subject or thread.
WITH evidence AS (
 SELECT 'TeamsMessage' AS Channel, r.instance AS Scope, r.event AS Item, r.revision AS Revision,
        r.fingerprint AS Fingerprint, r.kind AS Kind, o.observed_utc AS AtUtc,
        CASE WHEN d.category='OperationalDemand' THEN 'Identified'
             WHEN d.category='Inconclusive' THEN 'Inconclusive' ELSE 'None' END AS Role,
        d.priority AS Priority, r.conversation_kind AS Context, r.text_status AS TextStatus,
        NULL AS Deadline, 'None' AS Precision, NULL AS Parent, NULL AS ParentRevision, NULL AS ResponseSeconds,
        0 AS Conflict, r.configuration AS Partition,
        CASE WHEN r.conversation_kind IN ('Channel','Group') THEN r.conversation END AS GroupKey
 FROM revision r JOIN observation o USING(instance,seq)
 LEFT JOIN derived d USING(instance,event,revision)
 WHERE r.instance=@teams AND r.applied=1
 UNION ALL
 SELECT 'OutlookEmail', r.instance, r.message, r.revision, r.fingerprint, r.kind, r.occurred_utc,
        CASE WHEN r.responsibility='ExplicitRequestEvidence' AND r.category='OperationalDemand' THEN 'Identified'
             WHEN r.category='OperationalDemand' THEN 'Potential'
             WHEN r.category='Inconclusive' THEN 'Inconclusive' ELSE 'None' END,
        r.priority, 'Email', NULL, r.deadline_local, r.deadline_precision,
        r.response_parent, r.response_parent_revision, r.response_seconds, 0, r.method||':'||r.config_fingerprint,NULL
 FROM outlook_revision r WHERE r.instance=@mail
 UNION ALL
 SELECT o.surface, r.calendar_key, r.occurrence, r.revision, r.fingerprint, r.kind, min(o.observed_utc),
        'None', NULL, 'Calendar', NULL, NULL, 'None', NULL, NULL, NULL,
        EXISTS(SELECT 1 FROM cal_observation x WHERE x.calendar_key=r.calendar_key AND x.occurrence=r.occurrence
               AND x.revision=r.revision AND x.disposition='Conflict' AND x.source IN (@shared,@independent)),
        r.config_fingerprint,NULL
 FROM cal_revision r JOIN cal_observation o USING(calendar_key,occurrence,revision)
 WHERE o.source IN (@shared,@independent) AND o.disposition IN ('Accepted','Correction','Duplicate')
 GROUP BY r.calendar_key,r.occurrence,r.revision,o.surface
)
SELECT * FROM evidence ORDER BY Channel,Scope,Item,Revision LIMIT @limit;
