#!/usr/bin/env bash
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

# Sets one property of the default branding of the tenant's sign-in page, through Microsoft Graph:
#
#   set-branding.sh backgroundColor <color, such as #FFFFFF>
#   set-branding.sh bannerLogo|squareLogo|favicon <PNG file>
#
# GRAPH_TOKEN and GRAPH_ORGANIZATION hold the access token and the tenant's ID. curl reads the token from its standard
# input, so no process list shows it.
set -euo pipefail

property=$1
value=$2
: "${GRAPH_TOKEN:?is not set}" "${GRAPH_ORGANIZATION:?is not set}"
branding="https://graph.microsoft.com/v1.0/organization/${GRAPH_ORGANIZATION}/branding"

case "${property}" in
  backgroundColor)
    request=(--request PATCH --header 'Accept-Language: 0' --header 'Content-Type: application/json'
      --data "{\"backgroundColor\":\"${value}\"}" "${branding}")
    ;;
  bannerLogo | squareLogo | favicon)
    request=(--request PUT --header 'Content-Type: image/png' --data-binary "@${value}"
      "${branding}/localizations/0/${property}")
    ;;
  *)
    echo "set-branding.sh can't set ${property}" >&2
    exit 2
    ;;
esac

# The first request makes the branding the others change, so they may get a 404 at first. Sending any of them twice is safe.
printf 'header = "Authorization: Bearer %s"\n' "${GRAPH_TOKEN}" |
  curl --config - --fail --silent --show-error --max-time 30 --retry 4 --retry-all-errors --output /dev/null "${request[@]}"
