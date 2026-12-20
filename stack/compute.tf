data "oci_identity_availability_domains" "this" {
  compartment_id = var.tenancyOcid
}

data "oci_core_images" "ubuntu" {
  compartment_id           = var.compartmentOcid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

locals {
  availabilityDomain = data.oci_identity_availability_domains.this.availability_domains[0].name
  isFlexShape        = endswith(var.shape, ".Flex")
  dataDir            = "/srv/bytebite"
  dataDevice         = "/dev/oracleoci/oraclevdb"

  runtimeConfig = join("\n", [
    "DOMAIN=${var.duckdnsSubdomain}.duckdns.org",
    "DUCKDNS_SUBDOMAIN=${var.duckdnsSubdomain}",
    "API_IMAGE=${var.apiImage}",
    "REGION=${var.region}",
    "OS_NAMESPACE=${data.oci_objectstorage_namespace.this.namespace}",
    "BACKUP_BUCKET=${oci_objectstorage_bucket.backups.name}",
    "SECRET_POSTGRES_PASSWORD=${oci_vault_secret.app["postgres-password"].id}",
    "SECRET_ADMIN_SETUP_TOKEN=${oci_vault_secret.app["admin-setup-token"].id}",
    "SECRET_DUCKDNS_TOKEN=${oci_vault_secret.app["duckdns-token"].id}",
    "DATA_DIR=${local.dataDir}",
    "DATA_DEVICE=${local.dataDevice}",
    "",
  ])

  managedFiles = [
    { path = "/etc/bytebite/bytebite.conf", mode = "0644", content = local.runtimeConfig },
    { path = "/opt/bytebite/compose.yaml", mode = "0644", content = file("${path.module}/files/compose.yaml") },
    { path = "/opt/bytebite/Caddyfile", mode = "0644", content = file("${path.module}/files/Caddyfile") },
    { path = "/opt/bytebite/bin/lib.sh", mode = "0644", content = file("${path.module}/files/bin/lib.sh") },
    { path = "/opt/bytebite/bin/setup.sh", mode = "0755", content = file("${path.module}/files/bin/setup.sh") },
    { path = "/opt/bytebite/bin/fetch-secrets.sh", mode = "0755", content = file("${path.module}/files/bin/fetch-secrets.sh") },
    { path = "/opt/bytebite/bin/duckdns.sh", mode = "0755", content = file("${path.module}/files/bin/duckdns.sh") },
    { path = "/opt/bytebite/bin/backup.sh", mode = "0755", content = file("${path.module}/files/bin/backup.sh") },
    { path = "/etc/systemd/system/bytebite.service", mode = "0644", content = file("${path.module}/files/systemd/bytebite.service") },
    { path = "/etc/systemd/system/bytebite-duckdns.service", mode = "0644", content = file("${path.module}/files/systemd/bytebite-duckdns.service") },
    { path = "/etc/systemd/system/bytebite-duckdns.timer", mode = "0644", content = file("${path.module}/files/systemd/bytebite-duckdns.timer") },
    { path = "/etc/systemd/system/bytebite-backup.service", mode = "0644", content = file("${path.module}/files/systemd/bytebite-backup.service") },
    { path = "/etc/systemd/system/bytebite-backup.timer", mode = "0644", content = file("${path.module}/files/systemd/bytebite-backup.timer") },
    { path = "/etc/fail2ban/jail.d/sshd.local", mode = "0644", content = file("${path.module}/files/fail2ban-sshd.local") },
    { path = "/etc/docker/daemon.json", mode = "0644", content = file("${path.module}/files/docker-daemon.json") },
    { path = "/etc/ssh/sshd_config.d/10-bytebite.conf", mode = "0644", content = file("${path.module}/files/sshd.conf") },
  ]

  cloudInit = "#cloud-config\n${yamlencode({
    package_update  = true
    package_upgrade = true
    packages        = ["docker.io", "docker-compose-v2", "fail2ban", "iptables-persistent", "python3-venv", "unattended-upgrades"]
    write_files     = [for f in local.managedFiles : { path = f.path, permissions = f.mode, content = f.content }]
    runcmd          = [["bash", "/opt/bytebite/bin/setup.sh"]]
  })}"
}

resource "oci_core_instance" "api" {
  availability_domain = local.availabilityDomain
  compartment_id      = var.compartmentOcid
  display_name        = "byte-bite"
  shape               = var.shape

  dynamic "shape_config" {
    for_each = local.isFlexShape ? [1] : []

    content {
      ocpus         = var.ocpus
      memory_in_gbs = var.memoryGbs
    }
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.public.id
    assign_public_ip = true
    hostname_label   = "bytebite"
    nsg_ids          = [oci_core_network_security_group.api.id]
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu.images[0].id
    boot_volume_size_in_gbs = var.bootVolumeGbs
  }

  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }

  metadata = {
    ssh_authorized_keys = trimspace(file(pathexpand(var.sshPublicKeyPath)))
    user_data           = base64encode(local.cloudInit)
  }

  lifecycle {
    ignore_changes = [source_details[0].source_id]
  }

  depends_on = [oci_identity_policy.byteBite]
}

resource "oci_core_volume" "data" {
  compartment_id      = var.compartmentOcid
  availability_domain = local.availabilityDomain
  display_name        = "byte-bite-data"
  size_in_gbs         = var.dataVolumeGbs

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_core_volume_attachment" "data" {
  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.api.id
  volume_id       = oci_core_volume.data.id
  device          = local.dataDevice
}
