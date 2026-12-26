{{- define "everest.agentName" -}}
{{- printf "%s-agent" (include "chart.fullname" . | trunc 57 | trimSuffix "-") -}}
{{- end }}

{{- define "everest.agentAuthSecret" -}}
{{- default (printf "%s-auth" (include "everest.agentName" . | trunc 58 | trimSuffix "-")) .Values.agent.auth.existingSecret -}}
{{- end }}

{{- define "everest.agentTLSSecret" -}}
{{- default (printf "%s-tls" (include "everest.agentName" . | trunc 59 | trimSuffix "-")) .Values.agent.tls.existingSecret -}}
{{- end }}
