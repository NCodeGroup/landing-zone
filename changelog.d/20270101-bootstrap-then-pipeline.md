### Security

- Bootstrap, every change that can grant access or widen a pipeline, is applied from a shell with the owner's sign-in. Every other root is applied by a GitHub Actions pipeline of its own, from `main` alone, after the owner approves the run, with short-lived credentials that reach that root's state and resources only. No landing zone root has such a pipeline yet. ([ADR-1016](docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md))
