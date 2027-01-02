### Added

- The sign-in page of NCode Group's Microsoft tenant shows NCode's logos, favicon and background color. The mail pipeline applies them from `live/mail`, with the images of a pinned brand release. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1023](docs/decisions/1023-the-mail-pipeline-uploads-the-sign-in-pages-images-with-curl.md))

### Security

- Only the mail pipeline's apply job signs in to Microsoft, as an app that can change the sign-in page's branding and nothing else, and its token is in no plan, state or log. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1023](docs/decisions/1023-the-mail-pipeline-uploads-the-sign-in-pages-images-with-curl.md))
