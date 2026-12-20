variable "ociProfile" {
  type    = string
  default = "DEFAULT"
}

variable "region" {
  type    = string
  default = "sa-saopaulo-1"
}

variable "tenancyOcid" {
  type = string
}

variable "compartmentOcid" {
  type = string
}

variable "dynamicGroupName" {
  type        = string
  default     = "bytebite-vm"
  description = "Dynamic group created by hand that matches instances in the byte-bite compartment."
}

variable "adminCidr" {
  type        = string
  description = "The only address allowed on SSH, e.g. 203.0.113.7/32."

  validation {
    condition     = can(cidrhost(var.adminCidr, 0)) && var.adminCidr != "0.0.0.0/0"
    error_message = "adminCidr must be a CIDR and cannot be 0.0.0.0/0."
  }
}

variable "sshPublicKeyPath" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "duckdnsSubdomain" {
  type        = string
  description = "Only the subdomain: bytebite for bytebite.duckdns.org."
}

variable "duckdnsToken" {
  type      = string
  sensitive = true
}

variable "shape" {
  type        = string
  default     = "VM.Standard.A1.Flex"
  description = "VM.Standard.E2.1.Micro is the fallback when A1 is out of capacity."
}

variable "ocpus" {
  type    = number
  default = 1
}

variable "memoryGbs" {
  type    = number
  default = 6
}

variable "bootVolumeGbs" {
  type    = number
  default = 50
}

variable "dataVolumeGbs" {
  type    = number
  default = 50
}

variable "apiImage" {
  type    = string
  default = "ghcr.io/heliohd/byte-bite-api:latest"
}

variable "backupRetentionDays" {
  type    = number
  default = 30
}

variable "budgetAlertEmail" {
  type = string
}

variable "budgetAmount" {
  type        = number
  default     = 1
  description = "Monthly budget in the account currency; any real spend should alert."
}
