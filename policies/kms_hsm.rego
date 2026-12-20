# METADATA
# title: Master encryption keys must live in the HSM
# description: Software keys are exportable from the vault; the HSM-protected ones are not, and are still Always Free.
# custom:
#   id: BB002
#   avd_id: BB002
#   severity: HIGH
#   short_code: kms-hsm
#   recommended_action: Set protection_mode = "HSM".
#   input:
#     selector:
#       - type: terraform-raw
package user.bytebite.bb002

import rego.v1

deny contains res if {
  some module in input.modules
  some block in module.blocks
  block.kind == "resource"
  block.type == "oci_kms_key"
  block.attributes.protection_mode.value != "HSM"
  res := result.new(sprintf("key %s is not HSM-protected", [block.name]), block)
}

deny contains res if {
  some module in input.modules
  some block in module.blocks
  block.kind == "resource"
  block.type == "oci_kms_key"
  not block.attributes.protection_mode
  res := result.new(sprintf("key %s does not set protection_mode", [block.name]), block)
}
