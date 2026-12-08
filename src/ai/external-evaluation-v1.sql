CREATE TABLE ai_external_evaluation_config_v1 (
 singleton INTEGER PRIMARY KEY CHECK(singleton=1),
 revision TEXT NOT NULL,
 fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64),
 metadata TEXT NOT NULL,
 bundle_fingerprint TEXT NOT NULL CHECK(length(bundle_fingerprint)=64),
 phase TEXT NOT NULL CHECK(phase IN('Prepared','Running','Completed','Failed')),
 authorized INTEGER NOT NULL CHECK(authorized IN(0,1)),
 max_calls INTEGER NOT NULL CHECK(max_calls BETWEEN 1 AND 32),
 budget_micro_usd INTEGER NOT NULL CHECK(budget_micro_usd>0),
 eligible INTEGER NOT NULL CHECK(eligible>=0),
 selected INTEGER NOT NULL CHECK(selected BETWEEN 0 AND eligible)
) STRICT;
CREATE TABLE ai_external_evaluation_v1 (
 work_id INTEGER PRIMARY KEY REFERENCES ai_work(id),
 attempt_id TEXT NOT NULL UNIQUE CHECK(length(attempt_id)=32),
 channel TEXT NOT NULL CHECK(channel IN('TeamsMessage','OutlookEmail','TeamsAgenda','OutlookAgenda')),
 task TEXT NOT NULL CHECK(task IN('MessageSemantics','CalendarSemantics')),
 provider TEXT,
 connection_id TEXT,
 model TEXT,
 state TEXT NOT NULL CHECK(state IN('Reserved','NotAuthorized','NotConfigured','Disabled','CredentialMissing','BudgetExceeded','QuotaExceeded','RateLimited','CircuitOpen','Succeeded','Abstained','ConfigurationInvalid','ConfigurationOrRuntimeError','InvalidResponse','IncompleteOrInvalidResponse','SchemaValidationFailed','ConfigurationRejected','AuthenticationFailed','PaymentRequired','AuthorizationDenied','EndpointOrModelUnavailable','Timeout','RateLimitedOrQuotaExceeded','RedirectBlocked','ProviderError','HttpError','TransportOrResponseError')),
 started_utc TEXT NOT NULL,
 finished_utc TEXT,
 network_attempted INTEGER CHECK(network_attempted IN(0,1)),
 http_status INTEGER CHECK(http_status BETWEEN 100 AND 599),
 input_tokens INTEGER CHECK(input_tokens>=0),
 output_tokens INTEGER CHECK(output_tokens>=0),
 latency_ms INTEGER CHECK(latency_ms>=0),
 reserved_micro_usd INTEGER NOT NULL CHECK(reserved_micro_usd>=0),
 value TEXT CHECK(value IN('Demand','Informational','Individual','Coordination')),
 CHECK((state='Succeeded' AND value IS NOT NULL) OR (state<>'Succeeded' AND value IS NULL)),
 CHECK((state='Reserved' AND finished_utc IS NULL AND network_attempted IS NULL AND reserved_micro_usd>0) OR
       (state<>'Reserved' AND finished_utc IS NOT NULL AND network_attempted IS NOT NULL))
) STRICT;
CREATE INDEX ai_external_eval_connection_v1 ON ai_external_evaluation_v1(connection_id,started_utc);
