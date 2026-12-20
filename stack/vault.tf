resource "oci_kms_vault" "main" {
  compartment_id = var.compartmentOcid
  display_name   = "byte-bite"
  vault_type     = "DEFAULT"
}

resource "oci_kms_key" "secrets" {
  compartment_id      = var.compartmentOcid
  display_name        = "byte-bite-secrets"
  management_endpoint = oci_kms_vault.main.management_endpoint
  protection_mode     = "HSM"

  key_shape {
    algorithm = "AES"
    length    = 32
  }
}

resource "random_password" "postgres" {
  length  = 40
  special = false
}

resource "random_password" "adminSetupToken" {
  length  = 48
  special = false
}

locals {
  secrets = {
    postgres-password = random_password.postgres.result
    admin-setup-token = random_password.adminSetupToken.result
    duckdns-token     = var.duckdnsToken
  }
}

resource "oci_vault_secret" "app" {
  for_each = nonsensitive(toset(keys(local.secrets)))

  compartment_id = var.compartmentOcid
  vault_id       = oci_kms_vault.main.id
  key_id         = oci_kms_key.secrets.id
  secret_name    = "byte-bite-${each.key}"

  secret_content {
    content_type = "BASE64"
    content      = base64encode(local.secrets[each.key])
  }
}
