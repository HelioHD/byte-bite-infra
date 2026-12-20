data "oci_objectstorage_namespace" "this" {
  compartment_id = var.compartmentOcid
}

resource "oci_objectstorage_bucket" "backups" {
  compartment_id = var.compartmentOcid
  namespace      = data.oci_objectstorage_namespace.this.namespace
  name           = "byte-bite-backups"
  access_type    = "NoPublicAccess"
  versioning     = "Disabled"
  storage_tier   = "Standard"

  retention_rules {
    display_name = "keep-a-week"

    duration {
      time_amount = 7
      time_unit   = "DAYS"
    }
  }
}

resource "oci_objectstorage_object_lifecycle_policy" "backups" {
  namespace = data.oci_objectstorage_namespace.this.namespace
  bucket    = oci_objectstorage_bucket.backups.name

  rules {
    name        = "expire-old-backups"
    action      = "DELETE"
    is_enabled  = true
    target      = "objects"
    time_amount = var.backupRetentionDays
    time_unit   = "DAYS"
  }

  depends_on = [oci_identity_policy.byteBite]
}
