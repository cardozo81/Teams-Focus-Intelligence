-- One row per confirmed notice before aggregation; candidates are a separate unit.
WITH notices AS (
 SELECT n.*, o.surface
 FROM cal_notice n JOIN cal_observation o ON o.source=n.source AND o.delivery=n.delivery AND o.disposition='Notice'
 WHERE n.source IN (@shared,@independent)
), candidates AS (
 SELECT r.source,r.delivery,count(*) AS total,
        sum(r.evidence='Stable') AS stable,sum(r.evidence='Contextual') AS contextual,
        sum(r.evidence='Contradictory') AS contradictory,sum(r.evidence='Unknown') AS unknown
 FROM cal_relation r JOIN notices n ON n.source=r.source AND n.delivery=r.delivery
 GROUP BY r.source,r.delivery
), targets AS (
 SELECT r.source,r.delivery, v.kind,
        EXISTS(SELECT 1 FROM cal_observation x WHERE x.calendar_key=r.calendar_key AND x.occurrence=r.occurrence AND x.revision=v.revision AND x.disposition='Conflict') AS conflict
 FROM cal_relation r JOIN candidates c ON c.source=r.source AND c.delivery=r.delivery AND c.total=1 AND c.stable=1
 LEFT JOIN cal_revision v ON v.calendar_key=r.calendar_key AND v.occurrence=r.occurrence
   AND v.revision=(SELECT max(w.revision) FROM cal_revision w WHERE w.calendar_key=r.calendar_key AND w.occurrence=r.occurrence)
), evidence AS (
 SELECT n.surface,n.nature,n.direction,n.role,n.attention,
        coalesce(c.total,0) AS candidates,
        CASE WHEN c.total IS NULL THEN 'NoCandidate'
             WHEN c.contradictory>0 THEN 'Contradictory'
             WHEN c.total>1 THEN 'MultipleCandidates'
             WHEN c.stable=1 THEN 'StableObserved'
             WHEN c.contextual=1 THEN 'ContextualOnly'
             ELSE 'Unknown' END AS relation_state,
        CASE WHEN c.total=1 AND c.stable=1 THEN
          CASE WHEN t.kind IS NULL THEN 'TargetUnknown'
               WHEN t.conflict=1 THEN 'TargetConflict'
               WHEN t.kind='Cancelled' THEN 'TargetCancelled'
               WHEN t.kind='Deleted' THEN 'TargetDeleted'
               ELSE 'TargetObserved' END
          ELSE 'NotEstablished' END AS target_state
 FROM notices n LEFT JOIN candidates c ON c.source=n.source AND c.delivery=n.delivery
 LEFT JOIN targets t ON t.source=n.source AND t.delivery=n.delivery
)
SELECT surface,nature,direction,role,attention,relation_state,target_state,
       count(*) AS notices,sum(candidates) AS candidates
FROM evidence GROUP BY surface,nature,direction,role,attention,relation_state,target_state
ORDER BY surface,nature,direction,role,attention,relation_state,target_state;
