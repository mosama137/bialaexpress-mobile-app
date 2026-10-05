# Mobile Agent Handoff

Read [tawseel_client_driver_app_agents.md](tawseel_client_driver_app_agents.md)
first. It is the authoritative detailed guide for this customer/captain Flutter
repository; [README.md](README.md) covers setup and contracts. The guide's focused
September 30, 2026 handoff is separate from its older full source review.

The worktree now includes source-only numbered internal shipments for customer
and captain flows. See [API contract](../../deploy/internal-shipments.md). No
API schema migration, feature activation or app publication has occurred. New
creation is deliberately unavailable until the coordinated backend rollout.
Accepted internal orders retain their captain on logout and are recovered by the
ordinary assignment read after login; clearing local auth is not order cancellation.

- Inspect this repository's Git status and preserve existing/concurrent edits, ignored configuration and build artifacts. Never reset or clean the worktree to start a task.
- Keep documentation-only work to source/document inspection and `git diff --check`: no tests, analyzer, installs, codegen, builds, service commands or production flows. Do not read `.env`, secrets, signing material or credential-bearing logs.
- Do not commit, push, dispatch workflows, sign, publish or release without explicit approval. Pushed source and configured CI uploads are not evidence of a shipped mobile release.
- This is an independent repository at `/home/ubuntu/apps/api/.related_apps/client-captain-app`. The live API is `/home/ubuntu/apps/api`, relative path `../..`; its guide is [../../AGENTS.md](../../AGENTS.md). The admin app is `../admin-app`. Keep edits within the assigned repository; cross-repository work and deployment require separate scope and approval.
