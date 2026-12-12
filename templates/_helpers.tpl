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
Application name: the default Kubernetes auth role the app's RandomSecrets and VaultSecrets log in
with. Defaults to the release name.
*/}}
{{- define "helm-secrets.appName" -}}
{{- default .Release.Name .Values.appName | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Kubernetes auth of an app resource (RandomSecret, VaultSecret definition): the release-wide
`authentication`, then each given layer, merged key by key; an empty role becomes the app name.
Returns YAML.

Usage:
  {{ include "helm-secrets.appAuth" (dict "context" $ "layers" (list $config.authentication)) | fromYaml }}
*/}}
{{- define "helm-secrets.appAuth" -}}
{{- $auth := include "helm-secrets.merge" (concat (list .context.Values.authentication) .layers) | fromYaml -}}
{{- if not $auth.role -}}
{{- $_ := set $auth "role" (include "helm-secrets.appName" .context) -}}
{{- end -}}
{{- toYaml $auth -}}
{{- end }}

{{/*
Kubernetes auth of an admin resource (SecretEngineMount, Policy, KubernetesAuthEngineRole):
`vaultAdmin.authentication`, then the entry's own, merged key by key. Returns YAML.

Usage:
  {{ include "helm-secrets.adminAuth" (dict "context" $ "layer" $config.authentication) | fromYaml }}
*/}}
{{- define "helm-secrets.adminAuth" -}}
{{- include "helm-secrets.merge" (list .context.Values.vaultAdmin.authentication .layer) -}}
{{- end }}

{{/*
Namespace the admin resources are rendered into (`vaultAdmin.namespace`, required).
*/}}
{{- define "helm-secrets.adminNamespace" -}}
{{- required "vaultAdmin.namespace is required: admin resources log in with the admin role, keep them out of the app namespace" .Values.vaultAdmin.namespace }}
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
A key set to an empty value in a later layer does erase the earlier value (sprig mergeOverwrite).
Returns YAML: pipe it to fromYaml.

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
{{- fail (printf "%s: authentication.role is required (set it in %s or on the entry)" .where (default ".Values.authentication" .root)) }}
{{- end -}}
authentication:
  {{- toYaml .auth | nindent 2 }}
{{- with .conn }}
connection:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}
