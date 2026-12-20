# byte-bite-infra

[English](README.md) · **Português**

Terraform que sobe o backend do [Byte Bite](https://github.com/HelioHD/byte-bite-api) na Oracle Cloud
(Always Free, custo zero): rede, firewall, VM Ampere, disco do banco, Vault, backups e alerta de orçamento.
A VM sobe sozinha com cloud-init: Caddy (TLS) → API → Postgres, tudo em Docker.

> **Status:** código validado sem nuvem (`validate`, `terraform test` com provider simulado, tflint, trivy).
> **Ainda não foi aplicado numa conta real.** O que só dá pra provar com `apply` está na seção "Não testado".

## O que sobe

```
 internet ──443/80──▶ NSG ──▶ VM Ampere A1 (Ubuntu 24.04)
 seu IP ────22─────▶ NSG      ├─ Caddy  :80/:443  TLS Let's Encrypt, HSTS
                              ├─ API    (rede interna + saída)
                              └─ Postgres (só rede interna, sem porta)
                                 └─ disco em bloco /srv/bytebite
 VM ──instance principal──▶ Vault (lê segredos) · Object Storage (só grava backup)
```

| Arquivo | O que cria |
|---|---|
| `bootstrap/` | Só o bucket do state do Terraform (versionado, privado). Roda uma vez, com state local. |
| `stack/network.tf` | VCN, subnet pública, internet gateway, rota, **NSG** (443/80 pro mundo, 22 só pro seu IP) e a security list padrão **sem** a regra de SSH aberto que a Oracle cria. |
| `stack/compute.tf` | VM A1 Flex (1 OCPU / 6 GB por padrão), IMDSv1 desligado, cloud-init, disco de dados de 50 GB. |
| `stack/vault.tf` | Vault, chave AES no HSM e três segredos: senha do Postgres, token de setup do admin, token do DuckDNS. |
| `stack/storage.tf` | Bucket de backup privado, retenção mínima de 7 dias e expiração em 30. |
| `stack/iam.tf` | Política: a VM só **lê** segredos deste Vault e só **cria/lista** objetos no bucket de backup. |
| `stack/budget.tf` | Orçamento mensal com alerta de qualquer gasto real (era pra ser zero). |
| `stack/files/` | O que o cloud-init grava: compose, Caddyfile, scripts, units do systemd, sshd e fail2ban. |

## Por que essa arquitetura

| Decisão | Escolha | Alternativa descartada | Motivo |
|---|---|---|---|
| Firewall | **NSG** no VNIC + security list padrão esvaziada | security list | NSG é por recurso; a security list padrão vem com SSH aberto pro mundo |
| Segredos | **OCI Vault** lido na hora do boot (instance principal) | `user_data` / `.env` no git | `user_data` fica legível no metadata da instância e no console |
| State | **backend nativo `oci`** (com lock) | backend S3-compatível | o S3-compatível está deprecated e não tem lock |
| Disco do banco | **block volume** separado, `prevent_destroy` | boot volume | recriar a VM (postura imutável) não apaga o banco |
| Firewall do SO | **iptables da imagem** | UFW | a imagem Ubuntu da Oracle já vem com iptables rejeitando tudo menos 22, e a Oracle desaconselha UFW nela |
| Backup | **pg_dump + tar das fotos → bucket**, VM só cria objeto | VM com `manage` no bucket | VM invadida não consegue apagar nem sobrescrever backup |
| Scanner | **`trivy config`** + checks próprios em Rego | Checkov; tfsec | tfsec virou trivy; um scanner só = menos ruído e menos superfície de supply chain |
| Testes | **`terraform test` com `mock_provider`** | só `validate` | prova regras (SSH, IMDS, backup) sem conta e sem credencial no CI |
| DNS | **DuckDNS** atualizado pela VM a cada 10 min | IP reservado | sem custo; o IP efêmero muda se a VM for recriada e o DuckDNS acompanha |
| HTTP (80) | aberto, só pro redirect e o desafio ACME | só 443 | o Caddy renova o certificado por qualquer um dos dois desafios |

### Supply chain do CI

Em 2026, 76 tags da `aquasecurity/trivy-action` foram reescritas pra apontar pra código malicioso
(GHSA-69fq-xp46-6x23). Quem usava `@v0.x` rodou o malware sem mudar uma linha. Por isso aqui:

- toda action está **fixada por SHA**, não por tag;
- trivy, tflint e gitleaks são baixados direto do release e conferidos contra um **sha256 escrito no
  workflow**. O arquivo de checksums do próprio release não serve de prova, porque quem reescreve o
  release reescreve ele junto;
- `permissions: contents: read`, `persist-credentials: false` e nenhum segredo no CI. PR de fork não
  tem o que roubar;
- o Dependabot propõe as atualizações dos SHAs e dos providers.

## Checagens

| Camada | O que garante |
|---|---|
| `variable "adminCidr"` (validação) | `0.0.0.0/0` no SSH é recusado já no `plan` |
| `terraform test` (6 casos) | SSH só do seu IP; só 80/443 abertos pro mundo; security list padrão sem TCP; IMDSv1 desligado; nenhum segredo no `user_data`; backup privado e com expiração; fallback AMD sem `shape_config` |
| Checks próprios (`policies/`) | BB001 bucket público; BB002 chave fora do HSM. O CI também roda os checks contra `policies/testdata/insecure` e **falha se eles não acusarem** |
| trivy, tflint, gitleaks | checks prontos, lint e segredo no histórico inteiro |

Os testes foram conferidos ao contrário também: abrir o SSH pro mundo e religar o IMDSv1 faz
`terraform test` falhar.

## Passo a passo (uma vez)

**No console da Oracle** (o Terraform não cria isso de propósito: o usuário dele não tem poder fora do compartimento):

1. Criar o compartimento `byte-bite`.
2. Grupo `terraform-byte-bite`, usuário `terraform` sem senha nesse grupo, e a política na raiz:
   ```
   Allow group terraform-byte-bite to manage all-resources in compartment byte-bite
   Allow group terraform-byte-bite to read objectstorage-namespaces in tenancy
   Allow group terraform-byte-bite to inspect compartments in tenancy
   Allow group terraform-byte-bite to manage usage-budgets in tenancy
   ```
3. Grupo dinâmico `bytebite-vm` com a regra `ALL {instance.compartment.id = '<OCID do compartimento byte-bite>'}`.
4. Chave de API do usuário `terraform` → `~/.oci/config`.

**Aqui:**

```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # compartmentOcid
terraform init && terraform apply              # cria só o bucket do state
terraform output -raw backendConfig > ../stack/backend.hcl

cd ../stack
cp terraform.tfvars.example terraform.tfvars   # preencher
terraform init -backend-config=backend.hcl
terraform plan
terraform apply                                 # sempre manual
```

Depois do primeiro boot (5 a 10 min): `https://<subdominio>.duckdns.org/health`.
Pra carregar os reviews atuais: copiar o `reviews.json` pra `/srv/bytebite/export/` e rodar
`sudo docker compose --env-file /etc/bytebite/bytebite.conf -f /opt/bytebite/compose.yaml run --rm api node dist/cli/seed.js`.

## Custo e limites do Always Free

- A1: 2 OCPU / 12 GB no total da conta (desde 15/06/2026). Aqui usa 1 / 6, sobra metade pro honeypot.
- Disco: 50 GB de boot + 50 GB de dados, dentro dos 200 GB grátis.
- A Oracle pode recuperar VM grátis ociosa (CPU abaixo de 20% por 7 dias). Combina com ligar a VM só pra escrever review.
- "Out of capacity" na A1: trocar `shape = "VM.Standard.E2.1.Micro"` (AMD, 1 GB, também grátis).
- O alerta de orçamento dispara com qualquer gasto real.

## Não testado (precisa de `apply`)

- Nada disto rodou numa conta Oracle: o boot do cloud-init, o Vault lido pelo instance principal, o
  backup no bucket, a política de lifecycle, o DuckDNS e o certificado do Caddy.
- A regra de iptables assume o formato do `rules.v4` da imagem Ubuntu da Oracle.
- Se as chaves HSM e os segredos do Vault realmente não geram custo: conferir no Cost Analysis no primeiro mês.

## Limitações conhecidas

- As senhas geradas (`random_password`) também ficam no state. Por isso o bucket do state é privado,
  versionado, e só o usuário do Terraform acessa.
- O env dos containers fica gravado na config do Docker em disco (só root lê). O que se evita é segredo no git e no metadata.
- As fotos ficam no disco de dados (e no backup noturno), não no Object Storage, por enquanto.
- O SSH depende do seu IP: se ele mudar, atualizar `adminCidr` e rodar `apply`.
