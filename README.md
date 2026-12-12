# helm-secrets

![Version: 0.1.0](https://img.shields.io/badge/Version-0.1.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.8.42](https://img.shields.io/badge/AppVersion-0.8.42-informational?style=flat-square)

Delivers one application's secrets from OpenBao or Vault through vault-config-operator: RandomSecret generates values into a KV engine, VaultSecret renders them into Kubernetes Secrets.

**Homepage:** <https://github.com/Gilk260/helm-secrets>

## Scope

One release per application, in the application's namespace. The chart only renders
[vault-config-operator](https://github.com/redhat-cop/vault-config-operator) secret CRs:

- `RandomSecret`: generates a value with a password policy and writes it to a KV engine.
- `VaultSecret`: reads one or more OpenBao/Vault paths and renders them into a Kubernetes Secret.

The OpenBao configuration these CRs rely on (KV mount, policies, Kubernetes auth role) is not part
of this chart.

## Installation

```console
helm repo add helm-secrets https://gilk260.github.io/helm-secrets
helm repo update
helm install myapp-secrets helm-secrets/helm-secrets --namespace myapp -f values.yaml
```

## Prerequisites

- Kubernetes 1.25+
- Helm 3.x
- [vault-config-operator](https://github.com/redhat-cop/vault-config-operator) installed in the cluster
- OpenBao or HashiCorp Vault with Kubernetes auth enabled, and a role the release's service account can log in with

## Example

```yaml
authentication:
  role: myapp            # every resource logs in with this role unless it overrides it

randomSecrets:
  jwt:                   # written to kv-myapp/data/jwt, key "password"
    path: kv-myapp/data
    secretKey: password
    secretFormat:
      passwordPolicyName: default-password

vaultSecrets:
  myapp-jwt:             # Kubernetes Secret "myapp-jwt"
    vaultSecretDefinitions:
      jwt:               # referenced as .jwt in the output templates
        path: kv-myapp/data/jwt
    output:
      stringData:
        JWT_SECRET_KEY: '{{ .jwt.password }}'
```

### Values conventions

- Every collection is a dict keyed by name, `vaultSecretDefinitions` included, so a values file
  layered on top can override or disable (`null`) a single entry.
- `authentication` and `connection` are merged key by key: release-wide values, then the entry, then
  (for VaultSecrets) the definition. The most specific value wins.
- `RandomSecret` has no `refreshPeriod` unless you set one: the value is generated once and an
  existing value in the KV engine is kept.
- On KV v2, paths contain `/data`: a RandomSecret's `path` is the parent (`kv-myapp/data`, the
  operator appends the name), a VaultSecret definition's `path` is read verbatim (`kv-myapp/data/jwt`).

### Output templates

`output.stringData` values are Go templates rendered by the operator, not by Helm: Helm passes them
through unchanged. The operator exposes each definition under its name (KV v2 `data` is unwrapped,
so `.jwt.password`), with sprig's hermetic functions plus `toYaml`, `toJson`, `fromJson` and `lookup`.
Definition names must be valid template fields (letters, digits, `_`).

A bcrypt hash, for example for ntfy's `NTFY_AUTH_USERS`:

```yaml
vaultSecrets:
  ntfy-auth:
    vaultSecretDefinitions:
      alertmanager:
        path: kv-ntfy/data/alertmanager
    output:
      stringData:
        NTFY_AUTH_USERS: 'alertmanager:{{ bcrypt .alertmanager.password }}:user'
```

sprig's `bcrypt` uses cost 10 and a random salt, which ntfy accepts. Because of the salt, every render
produces a different hash for the same password. Leave `refreshPeriod` unset on such a VaultSecret:
a KV read has no lease, so the operator renders it once and again only when the Secret is changed or
deleted or the VaultSecret's spec changes. With a `refreshPeriod`, the Secret's content changes at every period.

## Maintainers

| Name | Email | Url |
| ---- | ------ | --- |
| Gilk | <Gilk260@gmail.com> |  |

## Source Code

* <https://github.com/Gilk260/helm-secrets>
* <https://github.com/redhat-cop/vault-config-operator>

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| authentication | object | `{"path": "kubernetes", "role": "", "serviceAccount": {"name": "default"}}` | Kubernetes auth used by every resource of this release. Each randomSecrets/vaultSecrets entry (and each vaultSecretDefinitions entry) may override any field; fields are merged key by key, the most specific wins. `role` must be set somewhere. Any other operator field (e.g. `namespace` for OpenBao namespaces) is passed through. |
| authentication.path | string | `"kubernetes"` | Mount path of the Kubernetes auth engine. |
| authentication.role | string | `""` | Auth role to log in with (required, here or per entry). |
| authentication.serviceAccount.name | string | `"default"` | Service account the operator logs in as, in the resource's namespace. |
| connection | object | `{}` | OpenBao/Vault connection used by every resource (address, timeOut, maxRetries, tLSConfig). Merged with each entry's own `connection`. Empty: the operator's own connection settings. |
| fullnameOverride | string | `""` | Override the full name (release + chart) used as the resource name prefix. |
| nameOverride | string | `""` | Override the chart name used in resource names. |
| randomSecrets | object | `{}` | RandomSecrets, keyed by name. The key is the secret name in the KV engine unless `name` is set: the operator writes to `<path>/<name>`, so on KV v2 `path` must contain `/data` (checked at render time). Set an entry to null to disable it. Fields: `path` (required), `secretKey` (required), `secretFormat.passwordPolicyName` or `secretFormat.inlinePasswordPolicy` (exactly one), `name`, `isKVSecretsEngineV2` (default true), `kvSecretRetainPolicy` (default Retain), `refreshPeriod` (unset: generated once, never rotated), `authentication`, `connection`. |
| vaultSecrets | object | `{}` | VaultSecrets, keyed by name. The key is the output Kubernetes Secret name unless `output.name` is set. Set an entry to null to disable it. Fields: `vaultSecretDefinitions` (required, a dict keyed by the name used in output templates; each `path` is read verbatim, so KV v2 paths contain `/data/`), `output.stringData` (required, Go templates rendered by the operator with sprig, e.g. `bcrypt`), `output.name`, `output.type` (default Opaque), `output.labels`, `output.annotations`, `refreshPeriod`, `refreshThreshold`, `syncOnResourceChange`, `authentication`, `connection`. |

## License

helm-secrets is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
