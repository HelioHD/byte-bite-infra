# METADATA
# title: Object Storage buckets must not be public
# description: Backups and Terraform state live in buckets; a public bucket leaks the database dump.
# custom:
#   id: BB001
#   avd_id: BB001
#   severity: CRITICAL
#   short_code: bucket-private
#   recommended_action: Set access_type = "NoPublicAccess".
#   input:
#     selector:
#       - type: terraform-raw
package user.bytebite.bb001

import rego.v1

deny contains res if {
  some module in input.modules
  some block in module.blocks
  block.kind == "resource"
  block.type == "oci_objectstorage_bucket"
  block.attributes.access_type.value != "NoPublicAccess"
  res := result.new(sprintf("bucket %s is not NoPublicAccess", [block.name]), block)
}

deny contains res if {
  some module in input.modules
  some block in module.blocks
  block.kind == "resource"
  block.type == "oci_objectstorage_bucket"
  not block.attributes.access_type
  res := result.new(sprintf("bucket %s has no explicit access_type", [block.name]), block)
}
