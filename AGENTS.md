# Mobile Agent Handoff

Read [tawseel_client_driver_app_agents.md](tawseel_client_driver_app_agents.md)
first. It is the authoritative detailed guide for this customer/captain Flutter
repository; [README.md](README.md) covers setup and contracts. The guide's focused
September 30, 2026 handoff is separate from its older full source review.

The October 5 [UI responsiveness audit](docs/ui-responsiveness-audit.md) records
the full route/widget checklist, local fixes and 604 passing mocked tests.
Native iPad support is now declared in source; iPhone remains portrait-only.
No app build/publication or physical-device verification accompanied this audit.
The checkout lacks its private `.env` asset; tests used an isolated manifest
without that asset declaration, not copied server credentials.

Numbered internal shipments for customer and captain flows are committed/pushed
app source; Git publication is not evidence of installed binaries. The API and
required schema were deployed on 2026-10-05 at approximately 13:01 UTC, initially
with creation disabled. Creation was separately activated at 13:15 UTC with
`INTERNAL_SHIPMENTS_ENABLED=true` after the user confirmed compatible
customer/captain/admin installations and older versions blocked. This is
user-reported rollout confirmation, not independently observed device E2E.
Application publication and distribution remain manual/user-managed; no
publication was performed here. See the canonical
[API contract and activation record](../../deploy/internal-shipments.md#creation-activation).
Accepted internal orders retain their captain on logout and are recovered by the
ordinary assignment read after login; clearing local auth is not order cancellation.

- Inspect this repository's Git status and preserve existing/concurrent edits, ignored configuration and build artifacts. Never reset or clean the worktree to start a task.
- Keep documentation-only work to source/document inspection and `git diff --check`: no tests, analyzer, installs, codegen, builds, service commands or production flows. Do not read `.env`, secrets, signing material or credential-bearing logs.
- Do not commit, push, dispatch workflows, sign, publish or release without explicit approval. Pushed source and configured CI uploads are not evidence of a shipped mobile release.
- This is an independent repository at `/home/ubuntu/apps/api/.related_apps/client-captain-app`. The live API is `/home/ubuntu/apps/api`, relative path `../..`; its guide is [../../AGENTS.md](../../AGENTS.md). The admin app is `../admin-app`. Keep edits within the assigned repository; cross-repository work and deployment require separate scope and approval.
