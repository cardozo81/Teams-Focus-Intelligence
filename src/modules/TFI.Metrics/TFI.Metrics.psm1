Set-StrictMode -Version Latest

function Test-TfiMetricShape($Value,[string[]]$Fields) {
    if ($Value -isnot [pscustomobject]) { return $false }
    $members=@($Value.PSObject.Properties)
    if ($members.Count -ne $Fields.Count) { return $false }
    foreach ($m in $members) {
        if ($m.MemberType -ne [Management.Automation.PSMemberTypes]::NoteProperty -or $m.Name -cnotin $Fields) { return $false }
    }
    return $true
}
function Get-TfiMetricHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false,$true).GetBytes($Text))).Replace('-','').ToLowerInvariant()) }
    finally { $sha.Dispose() }
}
function ConvertTo-TfiMetricUtc($Value) {
    if ($Value -is [datetime]) {
        if ($Value.Kind -ne [DateTimeKind]::Utc) { throw 'UTC inválido.' }
        return $Value
    }
    if ($Value -isnot [string] -or $Value -cnotmatch '\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,7})?Z\z') { throw 'UTC inválido.' }
    return [datetimeoffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}


function Get-TfiMetricCatalog {
    return (ConvertFrom-Json -InputObject @'
{
  "CatalogVersion": "1.0",
  "Definitions": [
    {
      "Id": "DELIVERY_COUNT",
      "Version": "1.0",
      "Scope": "DeliveryHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Entregas distintas admitidas no ledger",
      "Aggregation": "Sum",
      "Population": "Entregas distintas admitidas",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "DUPLICATE_COUNT",
      "Version": "1.0",
      "Scope": "DeliveryHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Novas entregas de revisão já conhecida",
      "Aggregation": "Sum",
      "Population": "Entregas distintas admitidas",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "DISTINCT_REVISION_COUNT",
      "Version": "1.0",
      "Scope": "DeliveryHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Revisões distintas admitidas, inclusive inconclusivas",
      "Aggregation": "Sum",
      "Population": "Entregas distintas admitidas",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "INTEGRITY_INCONCLUSIVE_COUNT",
      "Version": "1.0",
      "Scope": "DeliveryHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Revisões admitidas sem aplicação conclusiva",
      "Aggregation": "Sum",
      "Population": "Entregas distintas admitidas",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "OCCURRED_AT_UNKNOWN_COUNT",
      "Version": "1.0",
      "Scope": "DeliveryHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Entrega admitida sem horário de ocorrência",
      "Aggregation": "Sum",
      "Population": "Entregas distintas admitidas",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CAPTURED_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações lógicas aceitas",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "RECEIVED_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações recebidas",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "SENT_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações enviadas",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "DIRECTION_UNKNOWN_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações com direção desconhecida",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "DIRECT_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações em conversa direta",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "GROUP_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações em grupo",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CHANNEL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações em canal",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CONVERSATION_UNKNOWN_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Criações com tipo de conversa desconhecido",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CORRECTION_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Correções aplicadas incluindo exclusões",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "EDIT_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Edições aplicadas",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "DELETE_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Exclusões aplicadas",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_CLASSIFIED_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Revisão elegível com classificação produzida",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_CLASSIFIED_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Revisão elegível com classificação produzida",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_GREETING_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Saudação exclusiva comprovada",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_GREETING_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Saudação exclusiva comprovada",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_DEMAND_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Demanda operacional classificada",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_DEMAND_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Demanda operacional classificada",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_INCONCLUSIVE_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificação inconclusiva",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_INCONCLUSIVE_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificação inconclusiva",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_METHOD_RULES_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificação por regras",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_METHOD_RULES_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificação por regras",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_METHOD_INCONCLUSIVE_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Método inconclusivo",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_METHOD_INCONCLUSIVE_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Método inconclusivo",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_FORMAL_MENTION_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Menção formal observada",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_FORMAL_MENTION_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Menção formal observada",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_TEXT_REFERENCE_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Referência textual detectada",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_TEXT_REFERENCE_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Referência textual detectada",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_DEMAND_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal de demanda",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_DEMAND_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal de demanda",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_URGENCY_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de urgência",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_URGENCY_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de urgência",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_FAREWELL_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de despedida",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_FAREWELL_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de despedida",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_THANKS_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de agradecimento",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_THANKS_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de agradecimento",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_ACK_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de confirmação",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_ACK_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de confirmação",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_RELEVANT_SUBJECT_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de assunto relevante",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_RELEVANT_SUBJECT_SIGNAL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Sinal lexical de assunto relevante",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_P0_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P0",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_P0_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P0",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_P1_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P1",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_P1_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P1",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_P2_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P2",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_P2_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P2",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_P3_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P3",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_P3_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P3",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_P4_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P4",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_P4_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade P4",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_PRIORITY_PX_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade PX",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_PRIORITY_PX_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Prioridade PX",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_ATTENTION_ALERT_SIM_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada ALERT",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_ATTENTION_ALERT_SIM_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada ALERT na última revisão vigente, não emissão",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_ATTENTION_DEFER_SIM_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada DEFER",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_ATTENTION_DEFER_SIM_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada DEFER na última revisão vigente, não emissão",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_ATTENTION_SUPPRESS_SIM_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada SUPPRESS",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_ATTENTION_SUPPRESS_SIM_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada SUPPRESS na última revisão vigente, não emissão",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_ATTENTION_INCONCLUSIVE_SIM_COUNT",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada INCONCLUSIVE",
      "Aggregation": "Sum",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_ATTENTION_INCONCLUSIVE_SIM_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Decisão de atenção simulada INCONCLUSIVE na última revisão vigente, não emissão",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_EXCLUSIVE_GREETING_RATE",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Ratio",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Saudações exclusivas comprovadas / revisões classificadas, inclusive inconclusivas",
      "Aggregation": "RatioOfSums",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_EXCLUSIVE_GREETING_RATE",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Ratio",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Saudações exclusivas comprovadas / revisões classificadas, inclusive inconclusivas",
      "Aggregation": "RatioOfSums",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "REV_INCONCLUSIVE_RATE",
      "Version": "1.0",
      "Scope": "RevisionHistory",
      "Unit": "Ratio",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificações inconclusivas / classificações produzidas",
      "Aggregation": "RatioOfSums",
      "Population": "Revisões aplicadas elegíveis conforme métrica",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_INCONCLUSIVE_RATE",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Ratio",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Classificações inconclusivas / classificações produzidas",
      "Aggregation": "RatioOfSums",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_MESSAGE_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_RECEIVED_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes recebidas",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_SENT_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes enviadas",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_DIRECTION_UNKNOWN_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes de direção desconhecida",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_DIRECT_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes em conversa direta",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_GROUP_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes em grupo",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_CHANNEL_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes em canal",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    },
    {
      "Id": "CURRENT_CONVERSATION_UNKNOWN_COUNT",
      "Version": "1.0",
      "Scope": "Current",
      "Unit": "Count",
      "TimeBasis": "ObservedAtUtc",
      "Description": "Mensagens vigentes com tipo desconhecido",
      "Aggregation": "Sum",
      "Population": "Última revisão aplicada não excluída",
      "SharingScope": "Personal",
      "EvidenceType": "Synthetic"
    }
  ]
}
'@)
}

function New-TfiMetricError([string]$Code,[string]$Path) {
    return [pscustomobject]@{State='Error';Contributions=@();StockAction='None';DeliveryId=$null;PreviousRevision=$null;Error=[pscustomobject]@{
        SchemaVersion='1.0';Code=$Code;Path=$Path;Message='Contribuições rejeitadas; conservar os estados anteriores.'}}
}
function Get-TfiMetricWindow($At,[string]$Zone) {
    $utc=ConvertTo-TfiMetricUtc $At
    $tz=[TimeZoneInfo]::FindSystemTimeZoneById($Zone)
    $day=[DateTime]::SpecifyKind([TimeZoneInfo]::ConvertTimeFromUtc($utc,$tz).Date,[DateTimeKind]::Unspecified)
    $end=$day.AddDays(1)
    if ($tz.IsInvalidTime($day) -or $tz.IsInvalidTime($end) -or $tz.IsAmbiguousTime($day) -or $tz.IsAmbiguousTime($end)) { throw 'Limite de dia civil ambíguo ou inválido.' }
    $format="yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'"
    return [pscustomobject]@{
        Start=[TimeZoneInfo]::ConvertTimeToUtc($day,$tz).ToString($format,[Globalization.CultureInfo]::InvariantCulture)
        End=[TimeZoneInfo]::ConvertTimeToUtc($end,$tz).ToString($format,[Globalization.CultureInfo]::InvariantCulture)
    }
}
function Test-TfiMetricLineage($Event,$Record,[string[]]$Fields) {
    foreach ($name in $Fields) {
        if ($name -ceq 'ProcessedAtUtc') {
            if ((ConvertTo-TfiMetricUtc $Event.$name) -ne (ConvertTo-TfiMetricUtc $Record.$name)) { return $false }
        } elseif ($Event.$name -cne $Record.$name) { return $false }
    }
    return $true
}
function Get-TfiMetricContributions {
    [CmdletBinding()]
    param($CanonicalEvent,$IntegrityRecord,$MessageAnalysis,$Classification,$Attention,$SnapshotJson)
    $ErrorActionPreference='Stop'
    try {
        $e=$CanonicalEvent; $a=$MessageAnalysis; $c=$Classification; $n=$Attention
        $partition=@('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface')
        $common=@('SchemaVersion')+$partition+@('EventId','EventRevision','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','ProcessedAtUtc')
        $eventFields=$common+@('DeliveryId','OccurredAtUtc','ObservedAtUtc','Direction','ConversationKind','ConversationId','EventKind','FormalMention','TextStatus','Text')
        $intFields=$common+@('Decision','ReasonCode')
        $anlFields=$common+@('FormalMention','TextReference','ExclusiveGreeting','DemandSignal','EvidenceCodes','LimitationCodes')
        $clsFields=$common+@('ClassificationVersion','PrimaryCategory','SecondaryCategories','Relevance','Urgency','Involvement','Responsibility','ActionRequired','Priority','Method','EvidenceType','HeuristicConfidence','AiStatus','ReasonCodes','LimitationCodes')
        $atnFields=$common+@('EpisodeId','Priority','Decision','ReasonCode')
        Import-Module -Name (Join-Path $PSScriptRoot '../TFI.Contracts/TFI.Contracts.psd1') -Scope Local -ErrorAction Stop
        if (-not (Test-TfiMetricShape $e $eventFields) -or -not (TFI.Contracts\Test-TfiContract -Contract CanonicalEvent -Value $e).IsValid -or
            -not (Test-TfiMetricShape $IntegrityRecord @('DeliveryId','Decision','Previous')) -or
            -not (Test-TfiMetricShape $IntegrityRecord.Decision $intFields) -or
            -not (TFI.Contracts\Test-TfiContract -Contract IntegrityDecision -Value $IntegrityRecord.Decision).IsValid) {
            return (New-TfiMetricError 'TFI_MET_CONTRACT' '$.Input')
        }
        if ($e.CommunicationChannel -cne 'Teams' -or $e.SourceMode -cne 'Synthetic' -or $e.ClientSurface -cne 'Synthetic' -or $e.PolicyVersion -cne 'poc-synthetic-01') {
            return (New-TfiMetricError 'TFI_MET_POLICY' '$.Input')
        }
        $i=$IntegrityRecord.Decision
        if ($IntegrityRecord.DeliveryId -cne $e.DeliveryId -or -not (Test-TfiMetricLineage $e $i $common)) {
            return (New-TfiMetricError 'TFI_MET_LINEAGE' '$.Integrity')
        }
        # Verificação do snapshot vinculado, sem reanalisar conteúdo ou recalcular classificação.
        if ($SnapshotJson -isnot [string] -or $SnapshotJson.Length -lt 1 -or $SnapshotJson.Length -gt 1048576 -or $e.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z') {
            return (New-TfiMetricError 'TFI_MET_SNAPSHOT' '$.Snapshot')
        }
        $needle='"ConfigurationVersion":"'+$e.ConfigurationVersion+'"'; $marker='"ConfigurationVersion":"pending"'
        $original=$SnapshotJson.Replace($needle,$marker)
        if (($SnapshotJson.Length-$original.Length) -ne (2*($needle.Length-$marker.Length)) -or $e.ConfigurationVersion -cne ('cfg-'+(Get-TfiMetricHash $original))) {
            return (New-TfiMetricError 'TFI_MET_SNAPSHOT' '$.Snapshot')
        }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $s=ConvertFrom-Json -InputObject $SnapshotJson -DateKind String }
        else { $s=ConvertFrom-Json -InputObject $SnapshotJson }
        if (-not (Test-TfiMetricShape $s @('SnapshotVersion','BaseConfigurationVersion','LayerVersions','EffectiveConfiguration','ApplicationConfiguration','ChannelProfile','SourceIdentity','DictionaryDigest','RuleDigest','Terms','Rules')) -or $s.SnapshotVersion -cne '1.0') { return (New-TfiMetricError 'TFI_MET_SNAPSHOT' '$.Snapshot') }
        $cfg=$s.EffectiveConfiguration; $app=$s.ApplicationConfiguration; $profile=$s.ChannelProfile
        if (-not (TFI.Contracts\Test-TfiContract -Contract EffectiveConfiguration -Value $cfg).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ApplicationConfiguration -Value $app).IsValid -or
            -not (TFI.Contracts\Test-TfiContract -Contract ChannelProfile -Value $profile).IsValid) { return (New-TfiMetricError 'TFI_MET_SNAPSHOT' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','InstanceId','PolicyVersion','ConfigurationVersion','ChannelProfileVersion')) {
            if ($cfg.$name -cne $e.$name) { return (New-TfiMetricError 'TFI_MET_LINEAGE' '$.Snapshot') }
        }
        if (-not (Test-TfiMetricShape $s.SourceIdentity @('CommunicationChannel','SourceMode','InstanceId','SourceAdapterId','SourceAdapterVersion','ClientSurface','PortVersion','MaxBatchSize','ReadOnly','RequiresAuthorization','SupportsResume','ObservableEventKinds','SupportedFields','LimitationCodes'))) { return (New-TfiMetricError 'TFI_MET_SNAPSHOT' '$.Snapshot.SourceIdentity') }
        foreach ($name in $partition) {
            if ($s.SourceIdentity.$name -cne $e.$name) { return (New-TfiMetricError 'TFI_MET_LINEAGE' '$.Snapshot') }
        }
        if ($cfg.AiEnabled -or $cfg.RealCollectionEnabled -or $app.AiEnabled -or $app.RealCollectionEnabled -or -not $profile.Enabled -or
            $cfg.RuleVersion -cne '1.0' -or $profile.CommunicationChannel -cne 'Teams' -or 'Synthetic' -cnotin $profile.AllowedSourceModes -or $profile.GreetingScope -cne 'WholeMessage' -or $s.SourceIdentity.PortVersion -cne '1.0' -or
            $s.SourceIdentity.ReadOnly -isnot [bool] -or $s.SourceIdentity.RequiresAuthorization -isnot [bool] -or $profile.ChannelProfileVersion -cne $e.ChannelProfileVersion -or $s.SourceIdentity.ReadOnly -ne $true -or
            $s.SourceIdentity.RequiresAuthorization -ne $false) { return (New-TfiMetricError 'TFI_MET_POLICY' '$.Snapshot') }
        foreach ($name in @('CommunicationChannel','SourceMode','ConfigurationVersion','ChannelProfileVersion')) {
            if ($app.$name -cne $e.$name) { return (New-TfiMetricError 'TFI_MET_LINEAGE' '$.Snapshot') }
        }
        $at=ConvertTo-TfiMetricUtc $e.ProcessedAtUtc
        if ($at -lt (ConvertTo-TfiMetricUtc $e.ObservedAtUtc) -or $at -lt (ConvertTo-TfiMetricUtc $cfg.EffectiveFromUtc) -or
            ($null -ne $cfg.EffectiveUntilUtc -and $at -ge (ConvertTo-TfiMetricUtc $cfg.EffectiveUntilUtc))) {
            return (New-TfiMetricError 'TFI_MET_VIGENCY' '$.Input')
        }

        $reason=$i.ReasonCode; $decision=$i.Decision; $prior=$IntegrityRecord.Previous
        if ($null -ne $prior) {
            if (-not (Test-TfiMetricShape $prior @('EventRevision','EventKind','PolicyVersion','ConfigurationVersion','ChannelProfileVersion','Applied')) -or
                $prior.Applied -isnot [bool] -or ($prior.EventRevision -isnot [int] -and $prior.EventRevision -isnot [long]) -or
                $prior.EventRevision -lt 1 -or $prior.EventKind -cnotin @('Created','Edited','Deleted') -or $prior.PolicyVersion -cne 'poc-synthetic-01' -or
                $prior.ConfigurationVersion -isnot [string] -or $prior.ConfigurationVersion -cnotmatch '\Acfg-[a-f0-9]{64}\z' -or
                $prior.ChannelProfileVersion -isnot [string] -or $prior.ChannelProfileVersion -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\z') {
                return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity')
            }
        }
        if ($decision -ceq 'Accepted') {
            if ($reason -cne 'NewEvent' -or $e.EventKind -cne 'Created' -or $e.EventRevision -ne 1 -or $null -ne $prior) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        } elseif ($decision -ceq 'Correction') {
            if ($null -eq $prior -or -not $prior.Applied -or $prior.EventKind -ceq 'Deleted' -or $e.EventKind -cnotin @('Edited','Deleted') -or $e.EventRevision -le $prior.EventRevision) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
            $expected=if ($e.EventKind -ceq 'Edited') {'EditedRevision'} else {'DeletedRevision'}
            if ($e.EventRevision -gt ($prior.EventRevision+1)) { $expected+='Gap' }
            if ($reason -cne $expected) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        } elseif ($decision -ceq 'Duplicate') {
            if ($null -eq $prior -or $reason -cnotin @('RepeatedDelivery','RepeatedRevision','StaleRevision')) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        } elseif ($decision -ceq 'Inconclusive') {
            if ($reason -cnotin @('MissingBaseline','UnseenStaleRevision')) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        } elseif ($decision -ceq 'Rejected') {
            if ($reason -cnotin @('InvalidRevisionKind','DeliveryConflict','RevisionConflict','IdentityConflict','AfterDeletion')) { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        } else { return (New-TfiMetricError 'TFI_MET_INTEGRITY' '$.Integrity') }
        $h3=$null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h3-product-1.0'
        $h2=$h3 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h2-product-1.0')
        $h1=$h2 -or ($null -ne $s.LayerVersions.PSObject.Properties['ProductDefault'] -and $s.LayerVersions.ProductDefault -ceq 'sem03h1-product-1.0')
        $expectedVersion=if ($h3) {'1.3'} elseif ($h2) {'1.2'} elseif ($h1) {'1.1'} else {'1.0'}
        $expectedLexical=if ($h3) {'LexicalMethodV1_3'} elseif ($h2) {'LexicalMethodV1_2'} elseif ($h1) {'LexicalMethodV1_1'} else {'LexicalMethodV1'}
        $expectedRule=if ($h3) {'ClassificationRulesV1_3'} elseif ($h2) {'ClassificationRulesV1_2'} elseif ($h1) {'ClassificationRulesV1_1'} else {'ClassificationRulesV1'}
        $proofMap=@{ExclusiveThanks='ExclusiveThanksProven';ExclusiveFarewell='ExclusiveFarewellProven';SimpleAcknowledgment='SimpleAcknowledgmentProven'}
        $detectedMap=@{ExclusiveThanks='ThanksDetected';ExclusiveFarewell='FarewellDetected';SimpleAcknowledgment='AcknowledgmentDetected'}
        $allowedCategories=@('ExclusiveGreeting','OperationalDemand','Inconclusive')
        if ($h1) { $allowedCategories+=@('ExclusiveThanks','ExclusiveFarewell','SimpleAcknowledgment') }
        $contentMap=@{Informational='InformationalProven';Mixed='MixedProven';Social='SocialProven';NonWork='NonWorkProven'}
        if ($h3) { $allowedCategories+=@('Informational','Mixed','Social','NonWork') }
        $eligible=($decision -cin @('Accepted','Correction') -and $e.EventKind -cne 'Deleted')
        if ($eligible) {
            if (-not (Test-TfiMetricShape $a $anlFields) -or -not (TFI.Contracts\Test-TfiContract -Contract MessageAnalysis -Value $a).IsValid -or
                -not (Test-TfiMetricShape $c $clsFields) -or -not (TFI.Contracts\Test-TfiContract -Contract ClassificationResult -Value $c).IsValid -or
                -not (Test-TfiMetricShape $n $atnFields) -or -not (TFI.Contracts\Test-TfiContract -Contract AttentionDecision -Value $n).IsValid) { return (New-TfiMetricError 'TFI_MET_CONTRACT' '$.Derived') }
            if (-not (Test-TfiMetricLineage $e $a $common) -or -not (Test-TfiMetricLineage $e $c $common) -or -not (Test-TfiMetricLineage $e $n $common) -or
                $e.FormalMention -cne $a.FormalMention -or $n.Priority -cne $c.Priority) { return (New-TfiMetricError 'TFI_MET_LINEAGE' '$.Derived') }
            if ($c.ClassificationVersion -cne $expectedVersion -or $c.Responsibility -cne 'Unknown' -or $c.AiStatus -cne 'Disabled' -or $c.Method -cnotin @('RulesOnly','Inconclusive') -or
                $c.PrimaryCategory -cnotin $allowedCategories -or
                ($c.PrimaryCategory -ceq 'Inconclusive') -ne ($c.Method -ceq 'Inconclusive') -or $expectedLexical -cnotin $a.EvidenceCodes -or
                $expectedRule -cnotin $c.ReasonCodes -or
                ($c.PrimaryCategory -ceq 'ExclusiveGreeting' -and $a.ExclusiveGreeting -cne 'Yes') -or
                ($c.PrimaryCategory -ceq 'OperationalDemand' -and $a.DemandSignal -cne 'Yes')) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            if ($h1 -and ('LexicalMethodV1' -cin $a.EvidenceCodes -or 'ClassificationRulesV1' -cin $c.ReasonCodes)) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            if (($h2 -and ('LexicalMethodV1_1' -cin $a.EvidenceCodes -or 'ClassificationRulesV1_1' -cin $c.ReasonCodes)) -or
                (-not $h2 -and ('LexicalMethodV1_2' -cin $a.EvidenceCodes -or 'ClassificationRulesV1_2' -cin $c.ReasonCodes -or 'ImplicitDemandProven' -cin $a.EvidenceCodes -or 'ImplicitDemandProven' -cin $c.ReasonCodes -or 'DemandOptionalAmbiguous' -cin $a.LimitationCodes -or 'DemandOptionalAmbiguous' -cin $c.LimitationCodes)) -or
                ($h2 -and (('ImplicitDemandProven' -cin $a.EvidenceCodes) -ne ('ImplicitDemandProven' -cin $c.ReasonCodes) -or
                    ('DemandOptionalAmbiguous' -cin $a.LimitationCodes -and $c.PrimaryCategory -ceq 'OperationalDemand') -or
                    ('ImplicitDemandProven' -cin $a.EvidenceCodes -and ($a.DemandSignal -cne 'Yes' -or $e.ConversationKind -cne 'Direct' -or $e.Direction -cnotin @('Received','Sent') -or $e.FormalMention -cne 'No'))))) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            $h3Codes=@('InformationalProven','MixedProven','SocialProven','NonWorkProven')+@('IndependentDemandProven','LexicalMethodV1_3','ClassificationRulesV1_3')
            if ((-not $h3 -and @(@($a.EvidenceCodes)+@($c.ReasonCodes) | Where-Object { $_ -cin $h3Codes }).Count -gt 0) -or
                ($h3 -and ('LexicalMethodV1_2' -cin $a.EvidenceCodes -or 'ClassificationRulesV1_2' -cin $c.ReasonCodes -or 'LexicalMethodV1_3' -cnotin $c.ReasonCodes))) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            if ($contentMap.ContainsKey($c.PrimaryCategory)) {
                if (-not $h3 -or $contentMap[$c.PrimaryCategory] -cnotin $a.EvidenceCodes -or $contentMap[$c.PrimaryCategory] -cnotin $c.ReasonCodes -or
                    @($contentMap.Values | Where-Object { $_ -cin $a.EvidenceCodes }).Count -ne 1 -or @($contentMap.Values | Where-Object { $_ -cin $c.ReasonCodes }).Count -ne 1 -or
                    @(@($a.EvidenceCodes)+@($c.ReasonCodes) | Where-Object { $_ -cin @('DemandTermMatched','DemandDetected','UrgencyDetected','PersonalAlias','CollectiveReference','RelevantSubject','TechnicalDetected','ExclusiveThanksProven','ExclusiveFarewellProven','SimpleAcknowledgmentProven','ImplicitDemandProven','IndependentDemandProven') }).Count -gt 0 -or $a.DemandSignal -cne 'Unknown' -or $a.ExclusiveGreeting -cne 'No' -or $a.TextReference -cne 'No' -or
                    $e.TextStatus -cne 'Known' -or $e.FormalMention -cne 'No' -or $e.Direction -cnotin @('Received','Sent') -or $c.Priority -cne 'PX' -or $c.ActionRequired -cne 'Unknown' -or
                    $c.Method -cne 'RulesOnly' -or 'RuleMatched' -cnotin $c.ReasonCodes -or 'EvidenceConflict' -cin $c.LimitationCodes -or
                    ($e.Direction -ceq 'Received' -and $n.Decision -cne 'Inconclusive') -or ($e.Direction -ceq 'Sent' -and $n.ReasonCode -cne 'SentCommunication')) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            }
            if ($h3 -and (('IndependentDemandProven' -cin $a.EvidenceCodes) -ne ('IndependentDemandProven' -cin $c.ReasonCodes) -or
                ('IndependentDemandProven' -cin $a.EvidenceCodes -and ($a.DemandSignal -cne 'Yes' -or $c.Urgency -cne 'Unknown' -or $c.Priority -ceq 'P1' -or $e.ConversationKind -cne 'Direct' -or $e.FormalMention -cne 'No')))) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            if ($h1 -and $proofMap.ContainsKey($c.PrimaryCategory)) {
                $proof=$proofMap[$c.PrimaryCategory]; $detected=$detectedMap[$c.PrimaryCategory]
                if ($proof -cnotin $a.EvidenceCodes -or $proof -cnotin $c.ReasonCodes -or $detected -cnotin $a.EvidenceCodes -or
                    @($proofMap.Values | Where-Object { $_ -cin $a.EvidenceCodes }).Count -ne 1 -or @($proofMap.Values | Where-Object { $_ -cin $c.ReasonCodes }).Count -ne 1 -or
                    $a.DemandSignal -cne 'No' -or $a.TextReference -cne 'No' -or $a.ExclusiveGreeting -cne 'No' -or $e.TextStatus -cne 'Known' -or $e.FormalMention -cne 'No' -or
                    $c.Priority -cne 'P4' -or $c.ActionRequired -cne 'None' -or $c.Method -cne 'RulesOnly' -or 'RuleMatched' -cnotin $c.ReasonCodes -or 'EvidenceConflict' -cin $c.LimitationCodes -or
                    @($a.EvidenceCodes | Where-Object { $_ -cin (@('DemandDetected','DemandTermMatched','PersonalAlias','CollectiveReference','RelevantSubject','UrgencyDetected','TechnicalDetected')+@(@('GreetingDetected','FarewellDetected','ThanksDetected','AcknowledgmentDetected') | Where-Object { $_ -cne $detected })) }).Count -gt 0) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Derived') }
            }
            $expectedAttention=@{ExclusiveProtocol='Suppress';SentCommunication='Suppress';DirectionUnknown='Inconclusive';ClassificationUncertain='Inconclusive';UnsupportedPriority='Inconclusive';DemandUrgent='Alert';DemandRecommended='Alert';FocusActive='Defer';FocusUnknown='Defer';LowPriority='Defer';RepeatedAttention='Suppress'}
            if ($n.ReasonCode -cnotin @($expectedAttention.Keys) -or $n.Decision -cne $expectedAttention[$n.ReasonCode]) { return (New-TfiMetricError 'TFI_MET_METHOD' '$.Attention') }
        } elseif ($null -ne $a -or $null -ne $c -or $null -ne $n) { return (New-TfiMetricError 'TFI_MET_CONTRACT' '$.Derived') }
        if ($eligible) {
            $expectedPriority=@{DemandUrgent='P1';DemandRecommended='P2';FocusActive='P2';FocusUnknown='P2';LowPriority='P3';ExclusiveProtocol='P4';UnsupportedPriority='P0'}
            if (($expectedPriority.ContainsKey($n.ReasonCode) -and $n.Priority -cne $expectedPriority[$n.ReasonCode]) -or
                ($n.Decision -ceq 'Alert' -and ($c.PrimaryCategory -cne 'OperationalDemand' -or $e.Direction -cne 'Received' -or $c.ActionRequired -cne 'Recommended')) -or
                ($n.ReasonCode -ceq 'ExclusiveProtocol' -and ($e.Direction -cne 'Received' -or ($c.PrimaryCategory -cne 'ExclusiveGreeting' -and -not ($h1 -and $proofMap.ContainsKey($c.PrimaryCategory))))) -or
                ($n.ReasonCode -ceq 'SentCommunication' -and $e.Direction -cne 'Sent')) {
                return (New-TfiMetricError 'TFI_MET_METHOD' '$.Attention')
            }
        }
        if ($decision -ceq 'Rejected' -or ($decision -ceq 'Duplicate' -and $reason -ceq 'RepeatedDelivery')) {
            return [pscustomobject]@{State=if ($decision -ceq 'Rejected') {'Rejected'} else {'Replay'};Contributions=@();StockAction='None';DeliveryId=$e.DeliveryId;PreviousRevision=$null;Error=$null}
        }
        try { $window=Get-TfiMetricWindow $e.ObservedAtUtc $app.BusinessTimeZone }
        catch { return (New-TfiMetricError 'TFI_MET_WINDOW' '$.Period') }
        $catalog=Get-TfiMetricCatalog
        $definitions=@{}
        foreach ($d in $catalog.Definitions) { $definitions[$d.Id]=$d }
        $rows=[Collections.Generic.List[object]]::new()
        $uniqueIds=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        function Add-Metric([string]$Id,$Value,[string]$Status='Observed',[string]$Method='RulesOnly',$Denominator=$null) {
            $d=$definitions[$Id]
            if ($null -eq $d) { throw 'Métrica fora do catálogo.' }
            $parts=@($partition | ForEach-Object { $e.$_ })+@($e.PolicyVersion,$e.ConfigurationVersion,$e.ChannelProfileVersion,$e.EventId,[string]$e.EventRevision,$d.Scope,$d.Id,$d.Version,$window.Start,$window.End,$app.BusinessTimeZone)
            if ($d.Scope -ceq 'DeliveryHistory') { $parts+=@($e.DeliveryId) }
            $idHash=Get-TfiMetricHash (ConvertTo-Json -InputObject $parts -Compress)
            $numerator=$Value; $metricValue=$Value
            if ($Status -cne 'Observed') { $numerator=$null; $metricValue=$null; $Denominator=$null }
            elseif ($d.Unit -ceq 'Ratio') { $metricValue=[double]$Value/[double]$Denominator }
            $row=[pscustomobject][ordered]@{
                SchemaVersion='1.0';CommunicationChannel=$e.CommunicationChannel;SourceMode=$e.SourceMode;InstanceId=$e.InstanceId
                PeriodStartUtc=$window.Start;PeriodEndUtc=$window.End;BusinessTimeZone=$app.BusinessTimeZone;TimeBasis=$d.TimeBasis
                MetricId=$d.Id;MetricVersion=$d.Version;Unit=$d.Unit;MetricNumerator=$numerator;MetricDenominator=$Denominator;MetricValue=$metricValue;ValueStatus=$Status
                SourceAdapterId=$e.SourceAdapterId;SourceAdapterVersion=$e.SourceAdapterVersion;ClientSurface=$e.ClientSurface
                PolicyVersion=$e.PolicyVersion;ConfigurationVersion=$e.ConfigurationVersion;ChannelProfileVersion=$e.ChannelProfileVersion
                EventId=$e.EventId;EventRevision=$e.EventRevision;ContributionId=('mc-'+$idHash);Method=$Method
            }
            if (-not $uniqueIds.Add($row.ContributionId)) { throw 'Identidade duplicada.' }
            $rows.Add($row)
        }
        function Add-Volume([string]$Prefix) {
            Add-Metric ($Prefix+'RECEIVED_COUNT') ([int]($e.Direction -ceq 'Received'))
            Add-Metric ($Prefix+'SENT_COUNT') ([int]($e.Direction -ceq 'Sent'))
            Add-Metric ($Prefix+'DIRECTION_UNKNOWN_COUNT') ([int]($e.Direction -ceq 'Unknown'))
            foreach ($kind in @('Direct','Group','Channel','Unknown')) {
                $id=if ($kind -ceq 'Unknown') {'CONVERSATION_UNKNOWN_COUNT'} else {$kind.ToUpperInvariant()+'_COUNT'}
                Add-Metric ($Prefix+$id) ([int]($e.ConversationKind -ceq $kind))
            }
        }
        function Add-Tri([string]$Id,[string]$Signal,[string]$Method) {
            if ($Signal -ceq 'Yes') { Add-Metric $Id 1 'Observed' $Method }
            elseif ($Signal -ceq 'No') { Add-Metric $Id 0 'Observed' $Method }
            elseif ($Signal -ceq 'Unsupported') { Add-Metric $Id $null 'Unavailable' $Method }
            else { Add-Metric $Id $null 'Unknown' $Method }
        }
        Add-Metric 'DELIVERY_COUNT' 1
        Add-Metric 'DUPLICATE_COUNT' ([int]($decision -ceq 'Duplicate'))
        Add-Metric 'DISTINCT_REVISION_COUNT' ([int]($decision -cne 'Duplicate'))
        Add-Metric 'INTEGRITY_INCONCLUSIVE_COUNT' ([int]($decision -ceq 'Inconclusive'))
        Add-Metric 'OCCURRED_AT_UNKNOWN_COUNT' ([int]($null -eq $e.OccurredAtUtc))
        $stock='None'
        if ($decision -cin @('Accepted','Correction')) {
            Add-Metric 'CAPTURED_COUNT' ([int]($decision -ceq 'Accepted'))
            Add-Metric 'CORRECTION_COUNT' ([int]($decision -ceq 'Correction'))
            Add-Metric 'EDIT_COUNT' ([int]($e.EventKind -ceq 'Edited'))
            Add-Metric 'DELETE_COUNT' ([int]($e.EventKind -ceq 'Deleted'))
            if ($decision -ceq 'Accepted') { Add-Volume '' }
            if ($e.EventKind -ceq 'Deleted') { $stock='Retract' }
            else {
                $stock='Replace'
                Add-Metric 'CURRENT_MESSAGE_COUNT' 1
                Add-Volume 'CURRENT_'
                $method=$c.Method; $conflict='EvidenceConflict' -cin $c.LimitationCodes
                $active=@{}
                foreach ($term in $s.Terms) { if ($term.Definition.Enabled) { $active[$term.Definition.Category]=$true } }
                $signals=[ordered]@{URGENCY=@('UrgencyDetected','Urgency');FAREWELL=@('FarewellDetected','Farewell');THANKS=@('ThanksDetected','Thanks');ACK=@('AcknowledgmentDetected','Acknowledgment');RELEVANT_SUBJECT=@('RelevantSubject','Interest')}
                foreach ($prefix in @('REV_','CURRENT_')) {
                    Add-Metric ($prefix+'CLASSIFIED_COUNT') 1 'Observed' $method
                    Add-Metric ($prefix+'GREETING_COUNT') ([int]($c.PrimaryCategory -ceq 'ExclusiveGreeting')) 'Observed' $method
                    Add-Metric ($prefix+'DEMAND_COUNT') ([int]($c.PrimaryCategory -ceq 'OperationalDemand')) 'Observed' $method
                    Add-Metric ($prefix+'INCONCLUSIVE_COUNT') ([int]($c.PrimaryCategory -ceq 'Inconclusive')) 'Observed' $method
                    Add-Metric ($prefix+'METHOD_RULES_COUNT') ([int]($method -ceq 'RulesOnly')) 'Observed' $method
                    Add-Metric ($prefix+'METHOD_INCONCLUSIVE_COUNT') ([int]($method -ceq 'Inconclusive')) 'Observed' $method
                    Add-Tri ($prefix+'FORMAL_MENTION_COUNT') $e.FormalMention 'RulesOnly'
                    $reference=if ($conflict) {'Unknown'} else {$a.TextReference}
                    $demand=if ($conflict) {'Unknown'} else {$a.DemandSignal}
                    Add-Tri ($prefix+'TEXT_REFERENCE_COUNT') $reference $method
                    Add-Tri ($prefix+'DEMAND_SIGNAL_COUNT') $demand $method
                    foreach ($key in $signals.Keys) {
                        $signal='Unknown'; $pair=$signals[$key]
                        if (-not $conflict -and $e.TextStatus -ceq 'Known' -and $active.ContainsKey($pair[1])) {
                            $signal=if ($pair[0] -cin $a.EvidenceCodes) {'Yes'} else {'No'}
                        }
                        Add-Tri ($prefix+$key+'_SIGNAL_COUNT') $signal $method
                    }
                    foreach ($p in @('P0','P1','P2','P3','P4','PX')) {
                        Add-Metric ($prefix+'PRIORITY_'+$p+'_COUNT') ([int]($c.Priority -ceq $p)) 'Observed' $method
                    }
                    foreach ($choice in @('Alert','Defer','Suppress','Inconclusive')) {
                        Add-Metric ($prefix+'ATTENTION_'+$choice.ToUpperInvariant()+'_SIM_COUNT') ([int]($n.Decision -ceq $choice)) 'Observed' $method
                    }
                    # Fração comprovada entre todas as classificações, não estimativa de prevalência semântica.
                    Add-Metric ($prefix+'EXCLUSIVE_GREETING_RATE') ([int]($c.PrimaryCategory -ceq 'ExclusiveGreeting')) 'Observed' $method 1
                    Add-Metric ($prefix+'INCONCLUSIVE_RATE') ([int]($c.PrimaryCategory -ceq 'Inconclusive')) 'Observed' $method 1
                }
            }
        }
        # O envelope é produzido internamente, com no máximo 76 linhas ordinárias.
        # Validação integral antes de retorno: mesmos contratos e invariantes por linha,
        # uma leitura de catálogo por lote, sem devolver contribuições parciais.
        if (-not (TFI.Contracts\Test-TfiContract -Contract MetricContribution -MetricRows ($rows.ToArray())).IsValid) { throw 'Contribuição inválida.' }
        $previousRevision=$null
        if ($decision -ceq 'Correction') { $previousRevision=[long]$prior.EventRevision }
        if ($h1) {
            return [pscustomobject]@{State='Available';Contributions=$rows.ToArray();StockAction=$stock;DeliveryId=$e.DeliveryId;PreviousRevision=$previousRevision;Error=$null
                ClassificationVersion=$expectedVersion;PrimaryCategory=if ($eligible) {$c.PrimaryCategory} else {$null}}
        }
        return [pscustomobject]@{State='Available';Contributions=$rows.ToArray();StockAction=$stock;DeliveryId=$e.DeliveryId;PreviousRevision=$previousRevision;Error=$null}
    } catch { return (New-TfiMetricError 'TFI_MET_INTERNAL' '$') }
}
Export-ModuleMember -Function Get-TfiMetricCatalog,Get-TfiMetricContributions
