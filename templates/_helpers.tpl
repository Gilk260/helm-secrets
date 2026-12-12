{{/*
Chart name, with override support.
*/}}
{{- define "helm-secrets.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Fully qualified app name.
If fullnameOverride is set, use it. Otherwise combine release name + chart name,
unless the release name already contains the chart name.
Always truncated to 63 characters.
*/}}
{{- define "helm-secrets.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Resource name: <fullname>-<resourceName>-<resourceType>, truncated to 63 characters.

Usage:
  {{ include "helm-secrets.resourceName" (dict "context" $ "resourceName" "jwt" "resourceType" "randomsecret") }}
*/}}
{{- define "helm-secrets.resourceName" -}}
{{- $fullname := include "helm-secrets.fullname" .context -}}
{{- printf "%s-%s-%s" $fullname .resourceName .resourceType | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Chart label value.
*/}}
{{- define "helm-secrets.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to all resources.
*/}}
{{- define "helm-secrets.labels" -}}
helm.sh/chart: {{ include "helm-secrets.chart" . }}
app.kubernetes.io/name: {{ include "helm-secrets.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
{{- end }}

{{/*
Deep-merge a list of dicts, later ones winning key by key; null layers are skipped.
Empty values in a later layer do not erase earlier ones. Returns YAML: pipe it to fromYaml.

Usage:
  {{ include "helm-secrets.merge" (list $.Values.authentication $config.authentication) | fromYaml }}
*/}}
{{- define "helm-secrets.merge" -}}
{{- $out := dict -}}
{{- range . -}}
{{- $out = mergeOverwrite $out (deepCopy (default dict .)) -}}
{{- end -}}
{{- toYaml $out -}}
{{- end }}

{{/*
Render the authentication and connection fields of a spec (or a vaultSecretDefinition).
Fails when no layer sets authentication.role.

Usage:
  {{- include "helm-secrets.access" (dict "auth" $auth "conn" $conn "where" "randomSecrets.jwt") | nindent 2 }}
*/}}
{{- define "helm-secrets.access" -}}
{{- if not .auth.role }}
{{- fail (printf "%s: authentication.role is required (set it in .Values.authentication or on the entry)" .where) }}
{{- end -}}
authentication:
  {{- toYaml .auth | nindent 2 }}
{{- with .conn }}
connection:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}
