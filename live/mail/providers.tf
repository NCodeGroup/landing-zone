# CLOUDFLARE_API_TOKEN holds the pipeline job's own token, which .github/actions/pipeline-credentials reads from the audit
# account's Parameter Store.
provider "cloudflare" {}
