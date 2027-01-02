output "records" {
  description = "The DNS records the root manages, each as its name and type."
  value       = sort([for record in cloudflare_dns_record.mail : "${record.name} ${record.type}"])
}
