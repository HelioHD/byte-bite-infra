resource "oci_identity_policy" "byteBite" {
  compartment_id = var.compartmentOcid
  name           = "byte-bite-runtime"
  description    = "What the VM may do, and what Object Storage needs for the backup lifecycle."

  statements = [
    "Allow dynamic-group ${var.dynamicGroupName} to read secret-bundles in compartment id ${var.compartmentOcid} where target.vault.id = '${oci_kms_vault.main.id}'",
    "Allow dynamic-group ${var.dynamicGroupName} to manage objects in compartment id ${var.compartmentOcid} where all {target.bucket.name = '${oci_objectstorage_bucket.backups.name}', any {request.permission = 'OBJECT_CREATE', request.permission = 'OBJECT_INSPECT'}}",
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${var.compartmentOcid}",
  ]
}
