provider "sigsci" {
  # if i dont add this it errors: Provider configuration not present
  alias          = "firewall"
  corp           = "python"
  email          = var.ngwaf_email
  auth_token     = var.ngwaf_token
  fastly_api_key = var.fastly_key
}

resource "fastly_service_dictionary_items" "edge_security_dictionary_items" {
  count         = var.activate_ngwaf_service ? 1 : 0
  service_id    = fastly_service_vcl.pypi.id
  dictionary_id = one([for d in fastly_service_vcl.pypi.dictionary : d.dictionary_id if d.name == var.edge_security_dictionary])
  items = {
    Enabled : "100"
  }
  manage_items = false
}

resource "fastly_service_dynamic_snippet_content" "ngwaf_config_snippets" {
  for_each        = var.activate_ngwaf_service ? toset(["init", "miss", "pass", "deliver"]) : []
  service_id      = fastly_service_vcl.pypi.id
  snippet_id      = one([for d in fastly_service_vcl.pypi.dynamicsnippet : d.snippet_id if d.name == "ngwaf_config_${each.key}"])
  content         = "### Terraform managed ngwaf_config_${each.key}"
  manage_snippets = false
}

# NGWAF Edge Deployment on SignalSciences.net
resource "sigsci_edge_deployment" "ngwaf_edge_site_service" {
  count           = var.activate_ngwaf_service ? 1 : 0
  provider        = sigsci.firewall
  site_short_name = var.ngwaf_site_name
}

resource "sigsci_edge_deployment_service" "ngwaf_edge_service_link" {
  count            = var.activate_ngwaf_service ? 1 : 0
  provider         = sigsci.firewall
  site_short_name  = var.ngwaf_site_name
  fastly_sid       = fastly_service_vcl.pypi.id
  activate_version = var.activate_ngwaf_service
  percent_enabled  = var.ngwaf_percent_enabled
  depends_on = [
    sigsci_edge_deployment.ngwaf_edge_site_service,
    fastly_service_vcl.pypi,
    fastly_service_dictionary_items.edge_security_dictionary_items,
    fastly_service_dynamic_snippet_content.ngwaf_config_snippets,
  ]
}

resource "sigsci_edge_deployment_service_backend" "ngwaf_edge_service_backend_sync" {
  count                             = var.activate_ngwaf_service ? 1 : 0
  provider                          = sigsci.firewall
  site_short_name                   = var.ngwaf_site_name
  fastly_sid                        = fastly_service_vcl.pypi.id
  fastly_service_vcl_active_version = fastly_service_vcl.pypi.active_version
  depends_on = [
    sigsci_edge_deployment_service.ngwaf_edge_service_link,
  ]
}

# NGWAF Fastly Workspace

resource "fastly_ngwaf_workspace" "ngwaf_workspace" {
  count                           = var.activate_ngwaf_service ? 1 : 0
  auto_enable_new_virtual_patches = false
  client_ip_headers               = []
  default_blocking_response_code  = 406
  default_redirect_url            = null
  description                     = ""
  ip_anonymization                = null
  mode                            = "block"
  name                            = var.ngwaf_site_name
  attack_signal_thresholds {
    immediate   = false
    one_hour    = 1800
    one_minute  = 50
    ten_minutes = 350
  }
}


resource "fastly_ngwaf_alert_datadog_integration" "ngwaf_workspace_alert" {
  count = var.activate_ngwaf_service ? 1 : 0
  description = "Integrate NGWAF workspaces in warehouse with DD"
  key = var.datadog_fastly_key
  site = "us1"
  workspace_id = fastly_ngwaf_workspace.ngwaf_workspace[0].id
}
