resource "oci_objectstorage_bucket" "leaky" {
  access_type = "ObjectRead"
}
resource "oci_objectstorage_bucket" "implicit" {
  name = "x"
}
resource "oci_kms_key" "soft" {
  protection_mode = "SOFTWARE"
}
