# helm-secrets

![Version: 0.2.0](https://img.shields.io/badge/Version-0.2.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.8.42](https://img.shields.io/badge/AppVersion-0.8.42-informational?style=flat-square)

Administers one application in OpenBao or Vault through vault-config-operator: its KV mount, policies and Kubernetes auth roles, then its secrets (RandomSecret generates values into the KV engine, VaultSecret renders them into Kubernetes Secrets).

**Homepage:** <https://github.com/Gilk260/helm-secrets>

## Scope

One release per application, in the application's namespace. The chart administers that one
application in OpenBao/Vault through
[vault-config-operator](https://github.com/redhat-cop/vault-config-operator) CRs, in two groups:

| Group | CRs | Namespace | Logs in with |
|-------|-----|-----------|--------------|
| Admin | `SecretEngineMount` (the app's KV engine), `Policy`, `KubernetesAuthEngineRole` | `vaultAdmin.namespace` (`vault-admin`) | `vaultAdmin.authentication.role` (`vault-admin`) |
| Secrets | `RandomSecret`, `VaultSecret` | the release namespace | `authentication.role` (the app name) |

- `RandomSecret`: generates a value with a password policy and writes it to a KV engine.
- `VaultSecret`: reads one or more OpenBao/Vault paths and renders them into a Kubernetes Secret.

The operator logs a CR in with a service account of the CR's own namespace. An admin role can
write policies, which is all of OpenBao, so the admin CRs never go into the app namespace: they are
rendered into a dedicated namespace that runs no application. The app's own role reaches only what
its policies grant.

Platform-wide configuration (Kubernetes auth engine, password policies, audit, the admin role
itself) is not part of this chart: see [helm-vault-config](https://github.com/Gilk260/helm-vault-config).

### The KV mount is never deleted by a sync

Deleting a `SecretEngineMount` makes the operator unmount the engine, and the data in it is lost.
Mounts carry `argocd.argoproj.io/sync-options: Prune=false,Delete=false` and
`helm.sh/resource-policy: keep` by default (`vaultAdmin.mountAnnotations`), so removing the entry or
the release leaves the mount in place. Remove a mount by hand, after a backup.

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
- OpenBao or HashiCorp Vault with Kubernetes auth enabled
- An admin role (default `vault-admin`) bound to the service account `default` of `vaultAdmin.namespace`,
  allowed to manage secret engine mounts, ACL policies and Kubernetes auth roles (configured by
  helm-vault-config)

## Example

```yaml
appName: myapp           # default: the release name

# Admin CRs, rendered into vault-admin
secretEngineMounts:
  kv-myapp: {}           # KV v2 engine mounted at kv-myapp

policies:
  myapp:
    policy: |
      path "kv-myapp/data/*" {
        capabilities = ["create", "read", "update", "delete"]
      }
      path "kv-myapp/metadata/*" {
        capabilities = ["read", "list", "delete"]
      }
      path "sys/policies/password/default-password/generate" {
        capabilities = ["read"]
      }

kubernetesAuthEngineRoles:
  myapp: {}              # SA default of the release namespace, every policy above

# Secret CRs, rendered into the release namespace; they log in with the role "myapp" (appName)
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
  layered on top can override or disable (`null`) a single entry. An admin entry set to `{}` renders
  with every default (a KV v2 mount, a role bound to the release's policies).
- Defaults come from the release: `appName` is the release name, the secret CRs log in with the
  role `appName`, a role binds the release namespace and every policy of the release.
- `authentication` and `connection` are merged key by key: release-wide values (`vaultAdmin.*` for
  the admin CRs), then the entry, then (for VaultSecrets) the definition. The most specific value wins.
- Policy bodies are passed verbatim: OpenBao identity templating
  (`{{identity.entity.aliases.<accessor>.metadata.service_account_namespace}}`) reaches OpenBao unchanged.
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
| appName | string | `""` | Application name. Empty: the release name. It is the default `authentication.role` of the RandomSecrets and VaultSecrets, so name the app's kubernetesAuthEngineRoles entry after it. |
| authentication | object | `{"path": "kubernetes", "role": "<appName>", "serviceAccount": {"name": "default"}}` | Kubernetes auth used by every RandomSecret and VaultSecret of this release. Each randomSecrets/vaultSecrets entry (and each vaultSecretDefinitions entry) may override any field; fields are merged key by key, the most specific wins. Any other operator field (e.g. `namespace` for OpenBao namespaces) is passed through. |
| authentication.path | string | `"kubernetes"` | Mount path of the Kubernetes auth engine. |
| authentication.role | string | `""` | Auth role to log in with. Empty: the app name. |
| authentication.serviceAccount.name | string | `"default"` | Service account the operator logs in as, in the resource's namespace. |
| connection | object | `{}` | OpenBao/Vault connection used by every resource (address, timeOut, maxRetries, tLSConfig). Merged with each entry's own `connection`. Empty: the operator's own connection settings. |
| fullnameOverride | string | `""` | Override the full name (release + chart) used as the resource name prefix. |
| kubernetesAuthEngineRoles | object | `{}` | Kubernetes auth roles, keyed by name: the key is the role name unless `name` is set. `{}` binds the service account `default` of the release namespace to every policy of this release; null disables. Fields: `policies` (default: every `policies` entry), `targetServiceAccounts` (default `[default]`), `targetNamespaces` (default: the release namespace) or `targetNamespaceSelector`, `name`, `path` (auth mount, default kubernetes), `audience`, `aliasNameSource`, `tokenTTL`, `tokenMaxTTL`, `tokenExplicitMaxTTL`, `tokenNumUses`, `tokenPeriod`, `tokenNoDefaultPolicy`, `tokenBoundCIDRs`, `tokenType`, `authentication`, `connection`. |
| nameOverride | string | `""` | Override the chart name used in resource names. |
| policies | object | `{}` | ACL policies, keyed by name: the key is the policy name unless `name` is set. Null disables. Fields: `policy` (required, HCL, passed verbatim: OpenBao identity templating such as `{{identity.entity.aliases.<accessor>.metadata.service_account_namespace}}` reaches OpenBao unchanged), `name`, `type` (default acl), `authentication`, `connection`. |
| randomSecrets | object | `{}` | RandomSecrets, keyed by name. The key is the secret name in the KV engine unless `name` is set: the operator writes to `<path>/<name>`, so on KV v2 `path` must contain `/data` (checked at render time). Set an entry to null to disable it. Fields: `path` (required), `secretKey` (required), `secretFormat.passwordPolicyName` or `secretFormat.inlinePasswordPolicy` (exactly one), `name`, `isKVSecretsEngineV2` (default true), `kvSecretRetainPolicy` (default Retain), `refreshPeriod` (unset: generated once, never rotated), `authentication`, `connection`. |
| secretEngineMounts | object | `{}` | Secret engine mounts, keyed by name: the key is the mount path unless `name` is set (mounted at `<path>/<name>` when `path` is set). `{}` mounts a KV v2 engine; null disables. Fields: `type` (default kv), `options` (default `{version: "2"}` for kv; values rendered as strings), `name`, `path`, `description`, `config`, `local`, `sealWrap`, `externalEntropyAccess`, `annotations`, `authentication`, `connection`. |
| vaultAdmin.authentication | object | `{"path": "kubernetes", "role": "vault-admin", "serviceAccount": {"name": "default"}}` | Kubernetes auth of the admin CRs, merged key by key with each entry's `authentication`. |
| vaultAdmin.authentication.path | string | `"kubernetes"` | Mount path of the Kubernetes auth engine. |
| vaultAdmin.authentication.role | string | `"vault-admin"` | Admin role to log in with (required, here or per entry). |
| vaultAdmin.authentication.serviceAccount.name | string | `"default"` | Service account the operator logs in as, in `vaultAdmin.namespace`. |
| vaultAdmin.connection | object | `{}` | OpenBao/Vault connection of the admin CRs, merged with each entry's own `connection`. |
| vaultAdmin.mountAnnotations | object | Argo CD `Prune=false,Delete=false` and Helm `resource-policy: keep` | Default annotations of every SecretEngineMount. Deleting the CR unmounts the engine and destroys its data, so neither Argo CD nor Helm deletes it: remove a mount by hand. An entry's `annotations` replaces this dict (`{}` drops both). |
| vaultAdmin.namespace | string | `"vault-admin"` | Namespace the SecretEngineMount, Policy and KubernetesAuthEngineRole CRs are rendered into (required). Its service account logs in with `vaultAdmin.authentication.role`; run no app there. |
| vaultSecrets | object | `{}` | VaultSecrets, keyed by name. The key is the output Kubernetes Secret name unless `output.name` is set. Set an entry to null to disable it. Fields: `vaultSecretDefinitions` (required, a dict keyed by the name used in output templates; each `path` is read verbatim, so KV v2 paths contain `/data/`), `output.stringData` (required, Go templates rendered by the operator with sprig, e.g. `bcrypt`), `output.name`, `output.type` (default Opaque), `output.labels`, `output.annotations`, `refreshPeriod`, `refreshThreshold`, `syncOnResourceChange`, `authentication`, `connection`. |

## License

helm-secrets is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
