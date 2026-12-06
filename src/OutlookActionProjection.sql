-- Read-only evidence projection; each observed revision appears once per applicable basis.
WITH revisions AS (
 SELECT r.*, max(revision) OVER (PARTITION BY message) AS latest_revision,
        lag(revision) OVER (PARTITION BY message ORDER BY revision) AS prior_revision,
        lag(method) OVER (PARTITION BY message ORDER BY revision) AS prior_method,
        lag(config_fingerprint) OVER (PARTITION BY message ORDER BY revision) AS prior_config,
        lag(deadline_local) OVER (PARTITION BY message ORDER BY revision) AS prior_deadline
 FROM outlook_revision r WHERE instance=@instance
), replies AS (
 SELECT response_parent AS parent, response_parent_revision AS parent_revision,
        count(DISTINCT message) AS reply_count
 FROM revisions WHERE response_link='Verified' AND direction='Sent' AND involvement='Sender' AND kind<>'Deleted'
 GROUP BY response_parent,response_parent_revision
), frontier AS (
 SELECT max(business_day) AS as_of_day FROM outlook_observation WHERE instance=@instance
), evidence AS (
 SELECT r.*, f.as_of_day, coalesce(p.reply_count,0) AS observed_replies,
   CASE WHEN r.kind='Deleted' THEN 'RemovedRevision'
        WHEN r.method<>'outlook-rules-2.0' THEN 'NotEvaluated'
        WHEN r.category='Inconclusive' THEN 'Inconclusive'
        WHEN r.direction='Received' AND r.involvement='To' AND r.category='OperationalDemand'
             AND r.responsibility='ExplicitRequestEvidence' AND r.meeting_notice='None'
          THEN CASE WHEN coalesce(p.reply_count,0)>0 THEN 'ResponseObserved' ELSE 'PotentialAction' END
        ELSE 'NoActionEvidence' END AS action_state,
   CASE WHEN r.deadline_local IS NOT NULL THEN substr(r.deadline_local,7,4)||'-'||substr(r.deadline_local,4,2)||'-'||substr(r.deadline_local,1,2) END AS deadline_day
 FROM revisions r CROSS JOIN frontier f LEFT JOIN replies p ON p.parent=r.message AND p.parent_revision=r.revision
), classified AS (
 SELECT e.*,
   CASE WHEN action_state IN ('PotentialAction','ResponseObserved') THEN deadline_local END AS action_deadline,
   CASE WHEN action_state NOT IN ('PotentialAction','ResponseObserved') THEN 'NotEvaluated'
        WHEN deadline_precision='None' THEN 'NoExplicitDeadline'
        WHEN as_of_day IS NULL OR date(deadline_day) IS NULL THEN 'Unknown'
        WHEN deadline_day<as_of_day THEN 'PastCivilDay'
        WHEN deadline_day=as_of_day THEN 'SameCivilDay'
        ELSE 'FutureCivilDay' END AS deadline_state,
   CASE WHEN action_state IN ('PotentialAction','ResponseObserved') AND prior_revision=revision-1
              AND prior_method=method AND prior_config=config_fingerprint
              AND prior_deadline IS NOT NULL AND deadline_local IS NOT NULL
        THEN CASE WHEN prior_deadline<>deadline_local THEN 'ChangedEvidence' ELSE 'SameEvidence' END
        ELSE 'NotCompared' END AS deadline_change,
   CASE WHEN action_state IN ('PotentialAction','ResponseObserved') AND as_of_day>=occurred_day
        THEN CAST(julianday(as_of_day)-julianday(occurred_day) AS INTEGER) END AS age_days
 FROM evidence e
), population AS (
 SELECT 'History' AS basis,c.* FROM classified c
 UNION ALL
 SELECT 'Current' AS basis,c.* FROM classified c WHERE revision=latest_revision AND kind<>'Deleted'
)
SELECT basis,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,
       method,config_fingerprint,action_state,action_deadline,deadline_state,deadline_change,age_days,as_of_day,
       count(*) AS value
FROM population
GROUP BY basis,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,
         method,config_fingerprint,action_state,action_deadline,deadline_state,deadline_change,age_days,as_of_day
ORDER BY basis,method,config_fingerprint,business_day,direction,folder,involvement,party_scope,category,priority,attention,meeting_notice,
         action_state,action_deadline,deadline_state,deadline_change,age_days,as_of_day;
