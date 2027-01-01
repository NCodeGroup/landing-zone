output "domains" {
  description = "The domains whose nameservers this root manages."
  value       = sort(keys(porkbun_nameservers.this))
}

output "ds_records" {
  description = "The DS records this root manages, each named by its domain and key tag, such as ncode.io:2371."
  value       = sort(keys(porkbun_dnssec_record.this))
}
