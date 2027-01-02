output "nameservers" {
  description = "The nameservers Cloudflare assigns each zone, which live/registrar delegates its domain to."
  value       = { for name, zone in cloudflare_zone.mail : name => sort(zone.name_servers) }
}

output "ds_records" {
  description = "The DS record of each zone, which live/registrar publishes once the domain is delegated to the zone."
  value = {
    for name, dnssec in cloudflare_zone_dnssec.mail : name => {
      key_tag     = dnssec.key_tag
      algorithm   = dnssec.algorithm
      digest_type = dnssec.digest_type
      digest      = dnssec.digest
    }
  }
}

output "pipeline_tokens_expire_on" {
  description = "When the pipeline's tokens expire. An apply in the 30 days before it makes new ones."
  value       = { for name, token in cloudflare_account_token.pipeline : name => token.expires_on }
}
