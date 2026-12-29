---
created: 2026-12-28
updated: 2026-12-28
type: feature
status: open
priority: high
---

# Build and test vtome on ARM64 and x86 for every platform

**TLDR:** Makes sure vtome works on both processor types everywhere.

## Scope

- [ ] CI on pull requests for Windows, macOS and Linux, each on ARM64 and x86-64
- [ ] iOS and Android builds on pushes to `main`

## Facts

- `.github/workflows/` holds only `publish.yml`, so nothing runs before a release.

## Design questions

❓ **Q1** - **Graphics in CI**: Should CI run the drawing tests on a software graphics driver?

➡️ Yes. Hosted machines have no graphics card.

## Decided

- 2026-12-28, Q1: yes, the recommended answer, chosen by the agent under the owner's standing approval.
