resource "oci_budget_budget" "main" {
  compartment_id = var.tenancyOcid
  display_name   = "byte-bite"
  amount         = var.budgetAmount
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [var.compartmentOcid]
}

resource "oci_budget_alert_rule" "actual" {
  budget_id      = oci_budget_budget.main.id
  display_name   = "any-actual-spend"
  type           = "ACTUAL"
  threshold      = 1
  threshold_type = "PERCENTAGE"
  recipients     = var.budgetAlertEmail
  message        = "Byte Bite gerou custo na Oracle. Era pra ser zero: confira o Cost Analysis."
}

resource "oci_budget_alert_rule" "forecast" {
  budget_id      = oci_budget_budget.main.id
  display_name   = "forecast-spend"
  type           = "FORECAST"
  threshold      = 100
  threshold_type = "PERCENTAGE"
  recipients     = var.budgetAlertEmail
  message        = "A previsão do mês passou do orçamento do Byte Bite."
}
