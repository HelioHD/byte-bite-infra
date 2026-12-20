output "publicIp" {
  value = oci_core_instance.api.public_ip
}

output "url" {
  value = "https://${var.duckdnsSubdomain}.duckdns.org"
}

output "ssh" {
  value = "ssh ubuntu@${oci_core_instance.api.public_ip}"
}

output "imageName" {
  value = data.oci_core_images.ubuntu.images[0].display_name
}
