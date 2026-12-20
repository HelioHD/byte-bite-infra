resource "oci_core_vcn" "main" {
  compartment_id = var.compartmentOcid
  cidr_blocks    = ["10.20.0.0/16"]
  display_name   = "byte-bite"
  dns_label      = "bytebite"
}

resource "oci_core_internet_gateway" "main" {
  compartment_id = var.compartmentOcid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "byte-bite"
  enabled        = true
}

resource "oci_core_default_route_table" "main" {
  manage_default_resource_id = oci_core_vcn.main.default_route_table_id

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.main.id
  }
}

# The default security list opens SSH to the world; strip it so the NSG is the only way in.
resource "oci_core_default_security_list" "main" {
  manage_default_resource_id = oci_core_vcn.main.default_security_list_id

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"

    icmp_options {
      type = 3
      code = 4
    }
  }
}

resource "oci_core_subnet" "public" {
  compartment_id             = var.compartmentOcid
  vcn_id                     = oci_core_vcn.main.id
  cidr_block                 = "10.20.1.0/24"
  display_name               = "byte-bite-public"
  dns_label                  = "public"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_vcn.main.default_route_table_id
  security_list_ids          = [oci_core_vcn.main.default_security_list_id]
}

resource "oci_core_network_security_group" "api" {
  compartment_id = var.compartmentOcid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "byte-bite-api"
}

locals {
  ingressRules = {
    https = { port = 443, source = "0.0.0.0/0" }
    http  = { port = 80, source = "0.0.0.0/0" }
    ssh   = { port = 22, source = var.adminCidr }
  }
}

resource "oci_core_network_security_group_security_rule" "ingress" {
  for_each = local.ingressRules

  network_security_group_id = oci_core_network_security_group.api.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value.source
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = each.key

  tcp_options {
    destination_port_range {
      min = each.value.port
      max = each.value.port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress" {
  network_security_group_id = oci_core_network_security_group.api.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
}
