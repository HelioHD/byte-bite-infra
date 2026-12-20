# byte-bite-infra

**English** · [Português](README-pt-BR.md)

Terraform that brings up the [Byte Bite](https://github.com/HelioHD/byte-bite-api) backend on Oracle Cloud
(Always Free, zero cost): network, firewall, Ampere VM, database disk, Vault, backups and a budget alert.
The VM provisions itself with cloud-init: Caddy (TLS) → API → Postgres, all in Docker.

> **Status:** code checked without a cloud (`validate`, `terraform test` with a mocked provider, tflint, trivy).
> **It has not been applied to a real account yet.** What only an `apply` can prove is listed under "Not tested".

## What it creates

```
 internet ──443/80──▶ NSG ──▶ Ampere A1 VM (Ubuntu 24.04)
 your IP ───22─────▶ NSG      ├─ Caddy  :80/:443  Let's Encrypt TLS, HSTS
                              ├─ API    (internal network + egress)
                              └─ Postgres (internal network only, no port)
                                 └─ block volume /srv/bytebite
 VM ──instance principal──▶ Vault (reads secrets) · Object Storage (writes backups only)
```

| File | What it creates |
|---|---|
| `bootstrap/` | Only the Terraform state bucket (versioned, private). Run once, with local state. |
| `stack/network.tf` | VCN, public subnet, internet gateway, route, **NSG** (443/80 to the world, 22 to your IP only) and the default security list **without** the world-open SSH rule Oracle adds. |
| `stack/compute.tf` | A1 Flex VM (1 OCPU / 6 GB by default), IMDSv1 off, cloud-init, 50 GB data volume. |
| `stack/vault.tf` | Vault, an HSM-protected AES key and three secrets: Postgres password, admin setup token, DuckDNS token. |
| `stack/storage.tf` | Private backup bucket, 7-day minimum retention, expiry after 30 days. |
| `stack/iam.tf` | Policy: the VM may only **read** this Vault's secrets and only **create/list** objects in the backup bucket. |
| `stack/budget.tf` | Monthly budget that alerts on any real spend (it should be zero). |
| `stack/files/` | What cloud-init writes: compose file, Caddyfile, scripts, systemd units, sshd and fail2ban. |

## Why this architecture

| Decision | Choice | Rejected | Reason |
|---|---|---|---|
| Firewall | **NSG** on the VNIC + emptied default security list | security list | NSGs are per resource; the default security list ships with SSH open to the world |
| Secrets | **OCI Vault** read at boot (instance principal) | `user_data` / `.env` in git | `user_data` is readable from instance metadata and the console |
| State | **native `oci` backend** (with locking) | S3-compatible backend | the S3-compatible one is deprecated and has no lock |
| Database disk | separate **block volume**, `prevent_destroy` | boot volume | replacing the VM (immutable posture) does not wipe the database |
| OS firewall | **the image's iptables** | UFW | Oracle's Ubuntu image already rejects everything but 22 in iptables, and Oracle advises against UFW on it |
| Backups | **pg_dump + photo tarball → bucket**, VM can only create objects | VM with `manage` on the bucket | a compromised VM cannot delete or overwrite backups |
| Scanner | **`trivy config`** + custom Rego checks | Checkov; tfsec | tfsec became trivy; one scanner means less noise and less supply-chain surface |
| Tests | **`terraform test` with `mock_provider`** | `validate` only | proves rules (SSH, IMDS, backups) with no account and no credentials in CI |
| DNS | **DuckDNS** refreshed by the VM every 10 min | reserved IP | free; the ephemeral IP changes when the VM is replaced and DuckDNS follows |
| HTTP (80) | open, for the redirect and the ACME challenge only | 443 only | Caddy can renew through either challenge |

### CI supply chain

In 2026, 76 tags of `aquasecurity/trivy-action` were rewritten to point at malicious code
(GHSA-69fq-xp46-6x23). Anyone using `@v0.x` ran the malware without changing a line. So here:

- every action is **pinned by SHA**, not by tag;
- trivy, tflint and gitleaks are downloaded straight from the release and checked against a **sha256
  written in the workflow**. The release's own checksum file proves nothing, because whoever rewrites
  the release rewrites that file too;
- `permissions: contents: read`, `persist-credentials: false` and no secrets in CI. A fork PR has
  nothing to steal;
- Dependabot proposes SHA and provider updates.

## Checks

| Layer | What it guarantees |
|---|---|
| `variable "adminCidr"` (validation) | `0.0.0.0/0` on SSH is rejected at `plan` time |
| `terraform test` (6 cases) | SSH only from your IP; only 80/443 open to the world; no TCP on the default security list; IMDSv1 off; no secret in `user_data`; backups private and expiring; AMD fallback sends no `shape_config` |
| Custom checks (`policies/`) | BB001 public bucket; BB002 key outside the HSM. CI also runs the checks against `policies/testdata/insecure` and **fails if they don't fire** |
| trivy, tflint, gitleaks | built-in checks, lint, and secrets across the whole history |

The tests were checked the other way round as well: opening SSH to the world and turning IMDSv1 back on
makes `terraform test` fail.

## Step by step (once)

**In the Oracle console** (Terraform deliberately does not create these: its user has no power outside the compartment):

1. Create the `byte-bite` compartment.
2. Group `terraform-byte-bite`, a password-less `terraform` user in it, and this root policy:
   ```
   Allow group terraform-byte-bite to manage all-resources in compartment byte-bite
   Allow group terraform-byte-bite to read objectstorage-namespaces in tenancy
   Allow group terraform-byte-bite to inspect compartments in tenancy
   Allow group terraform-byte-bite to manage usage-budgets in tenancy
   ```
3. Dynamic group `bytebite-vm` with the rule `ALL {instance.compartment.id = '<byte-bite compartment OCID>'}`.
4. An API key for the `terraform` user → `~/.oci/config`.

**Here:**

```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # compartmentOcid
terraform init && terraform apply              # creates only the state bucket
terraform output -raw backendConfig > ../stack/backend.hcl

cd ../stack
cp terraform.tfvars.example terraform.tfvars   # fill in
terraform init -backend-config=backend.hcl
terraform plan
terraform apply                                 # always manual
```

After the first boot (5 to 10 min): `https://<subdomain>.duckdns.org/health`.
To load the current reviews: copy `reviews.json` to `/srv/bytebite/export/` and run
`sudo docker compose --env-file /etc/bytebite/bytebite.conf -f /opt/bytebite/compose.yaml run --rm api node dist/cli/seed.js`.

## Always Free cost and limits

- A1: 2 OCPU / 12 GB per account (since 2026-06-15). This uses 1 / 6, leaving half for the honeypot.
- Disk: 50 GB boot + 50 GB data, within the free 200 GB.
- Oracle may reclaim idle free VMs (CPU under 20% for 7 days). That fits turning the VM on only to write reviews.
- A1 "out of capacity": set `shape = "VM.Standard.E2.1.Micro"` (AMD, 1 GB, also free).
- The budget alert fires on any real spend.

## Not tested (needs an `apply`)

- None of this has run on an Oracle account: the cloud-init boot, Vault reads through the instance
  principal, the backup upload, the lifecycle policy, DuckDNS and Caddy's certificate.
- The iptables rule assumes the `rules.v4` layout of Oracle's Ubuntu image.
- Whether HSM keys and Vault secrets really cost nothing: check Cost Analysis in the first month.

## Known limitations

- The generated passwords (`random_password`) also live in the state. That is why the state bucket is
  private, versioned, and only the Terraform user can reach it.
- Container env ends up in Docker's on-disk config (root-only). What is avoided is secrets in git and in metadata.
- Photos live on the data volume (and in the nightly backup), not in Object Storage, for now.
- SSH depends on your IP: if it changes, update `adminCidr` and run `apply`.
