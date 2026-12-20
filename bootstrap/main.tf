terraform {
  required_version = ">= 1.12"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 10.0"
    }
  }
}

provider "oci" {
  config_file_profile = var.ociProfile
  region              = var.region
}

variable "ociProfile" {
  type    = string
  default = "DEFAULT"
}

variable "region" {
  type    = string
  default = "sa-saopaulo-1"
}

variable "compartmentOcid" {
  type        = string
  description = "OCID of the byte-bite compartment created by hand in the console."
}

variable "stateBucketName" {
  type    = string
  default = "byte-bite-tfstate"
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.compartmentOcid
}

resource "oci_objectstorage_bucket" "state" {
  compartment_id = var.compartmentOcid
  namespace      = data.oci_objectstorage_namespace.this.namespace
  name           = var.stateBucketName
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"
  storage_tier   = "Standard"

  lifecycle {
    prevent_destroy = true
  }
}

output "backendConfig" {
  description = "Paste into stack/backend.hcl."
  value       = <<-EOT
    bucket              = "${oci_objectstorage_bucket.state.name}"
    namespace           = "${data.oci_objectstorage_namespace.this.namespace}"
    key                 = "byte-bite/terraform.tfstate"
    region              = "${var.region}"
    config_file_profile = "${var.ociProfile}"
  EOT
}
