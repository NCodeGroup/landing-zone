# 1007. Every vendor that can bill NCode Group has a budget alert, sent to the owner's recovery mailbox

- **Status:** Accepted
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

A leaked credential, a runaway workload or a forgotten resource shows first on a bill. Several of NCode Group's vendors
bill by use: AWS, OCI, Akamai, Azure, Cloudflare, Grafana Cloud and GitHub; the registrar and the mail provider bill a
fixed amount. Most offer a budget, a spending limit or a usage alert. An alert sent to an address at one of NCode
Group's domains bounces when that domain's DNS or mail breaks, which is when it may matter most. The hosted platform's
bootstrap root creates a monthly budget alert for the platform's AWS account.

## Decision

1. Every vendor that bills by use has a budget alert that fires when the month's actual spend passes the amount the
   landing zone sets for it and, where the vendor forecasts, when the forecast passes it. A vendor whose use NCode
   Group expects to stay free, such as OCI for the lab, alerts at the first dollar.
2. Where a vendor offers a hard spending limit, as GitHub does for Actions and Packages, it is set to the amount the
   landing zone sets, which is zero where the use is expected to stay free.
3. AWS has one budget, in the management account, over the whole organization. No member account has a budget of its
   own.
4. Every alert goes to a sub-address of the owner's recovery mailbox, off NCode Group's domains, as owner logins do
   ([ADR-1003](1003-owner-logins-use-recovery-sub-addresses.md)).
5. A vendor that offers none of these is listed in the runbook, whose monthly step reads its invoice.
6. The amounts are code where the vendor's API sets them, and the runbook's steps where it doesn't.

## Options considered

- **Alerts to an address at NCode Group's brand domain.** Easy to route to several people, but silent when that domain
  breaks. Rejected.
- **Budgets on AWS alone.** AWS is one vendor of several that bill by use. Rejected.
- **Chosen:** a budget alert, or a spending limit, at every vendor that bills by use, sent off NCode Group's domains.

## Consequences

- A cost spike at any vendor reaches the owner within the vendor's alerting delay.
- The management account owns the AWS budget, and the platform's bootstrap root holds none, as the split with
  `identity-platform` says.
- Each vendor added gets its budget before a product builds on it.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 8.
