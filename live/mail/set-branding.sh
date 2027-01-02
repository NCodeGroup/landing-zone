#!/usr/bin/env bash
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

# Sets one property of the default branding of the tenant's sign-in page, through Microsoft Graph:
#
#   set-branding.sh backgroundColor <color, such as #FFFFFF>
#   set-branding.sh bannerLogo|squareLogo|favicon <PNG file>
#
# The color comes first: it also makes the branding of a tenant that has none. GRAPH_TOKEN and GRAPH_ORGANIZATION hold
# the access token and the tenant's ID. curl reads the token from its standard input, so no process list shows it.
set -euo pipefail

property=$1
value=$2
: "${GRAPH_TOKEN:?is not set}" "${GRAPH_ORGANIZATION:?is not set}"
branding="https://graph.microsoft.com/v1.0/organization/${GRAPH_ORGANIZATION}/branding"
reply=$(mktemp)
trap 'rm -f "${reply}"' EXIT

graph() {
  printf 'header = "Authorization: Bearer %s"\n' "${GRAPH_TOKEN}" |
    curl --config - --silent --show-error --max-time 30 --retry 4 --retry-all-errors --output "${reply}" "$@"
}

# Sends a request, and fails when Microsoft refuses it. A new branding can take a moment to be found, so a 404 is tried
# again. Of the reply, only the error's code goes to the log, which is public.
send() {
  graph --fail-with-body "$@" || {
    echo "Microsoft Graph refused ${property}: $(jq -er '.error.code' "${reply}" 2> /dev/null || echo 'no error code')" >&2
    exit 1
  }
}

# Sends a request and prints its HTTP status.
status() {
  graph --write-out '%{http_code}' "$@"
}

case "${property}" in
  backgroundColor)
    json=(--header 'Content-Type: application/json' --data)
    color="\"backgroundColor\":\"${value}\""
    found=$(status --header 'Accept-Language: 0' "${branding}")
    case "${found}" in
      200)
        # An apply that stopped halfway can have left the localized branding below.
        left=$(status --request DELETE "${branding}/localizations/en-US")
        [[ "${left}" == 204 || "${left}" == 404 ]] || { echo "Deleting the en-US branding got ${left}" >&2; exit 1; }
        ;;
      404)
        # Microsoft makes the default branding only along with a localized one, which would hide the default's images.
        send --request POST "${json[@]}" "{\"id\":\"en-US\",${color}}" "${branding}/localizations"
        send --request DELETE "${branding}/localizations/en-US"
        ;;
      *)
        echo "Reading the branding got ${found}" >&2
        exit 1
        ;;
    esac
    send --request PATCH --header 'Accept-Language: 0' "${json[@]}" "{${color}}" "${branding}"
    ;;
  bannerLogo | squareLogo | favicon)
    send --request PUT --header 'Content-Type: image/png' --data-binary "@${value}" \
      "${branding}/localizations/0/${property}"
    ;;
  *)
    echo "set-branding.sh can't set ${property}" >&2
    exit 2
    ;;
esac
