# Tracker_HUD — Outstanding Audit Queue

**Review date:** 2026-12-07 (Australia/Brisbane)  
**Branch:** `main`  
**Agent corrections reviewed:** `aa912a54d7b5c8ced5a96fdb971fb5dd7c0b2429`  
**Audit scope:** documentation reconciliation for proposed `v0.9.1` pre-alpha; **alpha release remains deferred**.

This file contains **only outstanding instructions** for the development agent. Earlier AN-001–AN-004 documentation findings were removed following independent inspection of the agent's diff, repository documentation/source, and the private `TrackerHUD_Audit_Evidence_aa912a5.md` and dated audit handoff. Their clearance means those **documentation acceptance conditions** were met; it is **not** independent rerunning/certification of every historical native test or manual interaction. AN-006 was previously removed after the private evidence/handoff archive was located. Resolution history remains in Git commits and private handoffs.

## AN-005 — Final pre-tag verification and revision-exact handoff

**Status:** Awaiting verification. **Owner:** Development agent supplies final evidence; independent auditor clears this item; maintainer alone authorises tags/releases.

**Confirmed so far:** `aa912a5` made ten documentation-only corrections. Documentation reviewed states CH335 **343/343** at the earlier native-tested `c052115`, not at the documentation commits. The private evidence report provides historical log fingerprints, source mappings, scope limitations, and the agent's HOLD recommendation. Current documentation preserves the original-width/accessibility limitations (observed 32/52/78), deferred C++/ASM timing investigation and frozen Recorder v1. No fresh Windows/Neovim run at the current documentation HEAD has been independently confirmed. The private history includes the 2026-12-07 `AUDIT_aa912a5` handoff and evidence.

**Remaining development-agent actions (no runtime or feature changes authorised):**

1. **After pulling current `main` on ERIDU**, return the exact `git rev-parse HEAD`, branch, and `git status --porcelain` output (or an explicit explanation if the local environment is inaccessible). Report any differences from published `main`; do not discard local work to manufacture a clean state.
2. Confirm `v0.9.0` still references its existing release baseline and **check** whether `v0.9.1` exists at that time. Do not create, move or publish a tag. Confirm that changes since native-tested `c052115` remain documentation-only, separately identifying the audit-queue updates.
3. Provide a concise final **private** handoff dated to the checked HEAD with the ten-document correction summary, this audit clearance, original CH335 evidence identifiers/hashes, any checks actually rerun (or explicitly **none**), unverified CH334/CH326 originals, deferred interactive/accessibility/performance limitations, and a recommendation **ready for maintainer tag decision** or **hold**, with the reason. Preserve the earlier private handoff entries; never push private evidence or raw logs to the repo.
4. State the final working-tree status and what evidence would justify the proposed `v0.9.1` **pre-alpha documentation checkpoint**. Do not imply that 343/343 is a new test result at audit HEAD. If any fresh check fails, report exact output and revision. **No alpha release, Recorder expansion, or Polish and Improve campaign** without explicit maintainer approval.

**Reviewer acceptance / next cycle:** Return the final handoff and evidence to the maintainer. The independent auditor checks the exact revision and results, updates or removes **AN-005**, and leaves an empty `AUDIT_NOTES.md` when nothing remains outstanding. The implementing agent must not self-clear it. An empty audit queue is not universal software or release certification.
