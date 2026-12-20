mock_provider "oci" {
  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [{ name = "xyz:SA-SAOPAULO-1-AD-1", compartment_id = "ocid1.tenancy.oc1..test", id = "ocid1.ad.test" }]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [{ id = "ocid1.image.oc1..ubuntu", display_name = "Canonical-Ubuntu-24.04-aarch64-test" }]
    }
  }

  mock_data "oci_objectstorage_namespace" {
    defaults = {
      namespace = "testns"
    }
  }
}

mock_provider "random" {}

variables {
  tenancyOcid      = "ocid1.tenancy.oc1..test"
  compartmentOcid  = "ocid1.compartment.oc1..test"
  adminCidr        = "203.0.113.7/32"
  sshPublicKeyPath = "tests/fake_ed25519.pub"
  duckdnsSubdomain = "bytebite"
  duckdnsToken     = "not-a-real-token"
  budgetAlertEmail = "alerts@example.com"
}

run "sshOnlyFromAdmin" {
  command = plan

  assert {
    condition     = oci_core_network_security_group_security_rule.ingress["ssh"].source == "203.0.113.7/32"
    error_message = "SSH must only accept the admin CIDR."
  }

  assert {
    condition = alltrue([
      for key, rule in oci_core_network_security_group_security_rule.ingress :
      rule.source != "0.0.0.0/0" || contains([80, 443], rule.tcp_options[0].destination_port_range[0].min)
    ])
    error_message = "Only ports 80 and 443 may be open to the world."
  }
}

run "defaultSecurityListHasNoSsh" {
  command = plan

  assert {
    condition     = length([for rule in oci_core_default_security_list.main.ingress_security_rules : rule if rule.protocol != "1"]) == 0
    error_message = "The default security list must not open any TCP/UDP port; the NSG is the only way in."
  }
}

run "instanceIsHardened" {
  command = apply

  assert {
    condition     = oci_core_instance.api.instance_options[0].are_legacy_imds_endpoints_disabled == true
    error_message = "IMDSv1 must be disabled."
  }

  assert {
    condition     = !strcontains(base64decode(oci_core_instance.api.metadata.user_data), "not-a-real-token")
    error_message = "Secrets must come from Vault at boot, never through user_data."
  }

  assert {
    condition     = strcontains(base64decode(oci_core_instance.api.metadata.user_data), "DOMAIN=bytebite.duckdns.org")
    error_message = "cloud-init must carry the runtime config."
  }
}

run "backupsArePrivateAndExpire" {
  command = plan

  assert {
    condition     = oci_objectstorage_bucket.backups.access_type == "NoPublicAccess"
    error_message = "The backup bucket must be private."
  }

  assert {
    condition     = length(oci_objectstorage_object_lifecycle_policy.backups.rules) == 1 && alltrue([for rule in oci_objectstorage_object_lifecycle_policy.backups.rules : rule.action == "DELETE" && tonumber(rule.time_amount) == 30])
    error_message = "Backups must expire after the retention window."
  }
}

run "rejectsWorldSsh" {
  command = plan

  variables {
    adminCidr = "0.0.0.0/0"
  }

  expect_failures = [var.adminCidr]
}

run "amdMicroFallbackHasNoShapeConfig" {
  command = plan

  variables {
    shape = "VM.Standard.E2.1.Micro"
  }

  assert {
    condition     = length(oci_core_instance.api.shape_config) == 0
    error_message = "Fixed shapes must not send shape_config."
  }
}
