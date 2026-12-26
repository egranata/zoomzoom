# Independent M3.6 navigation proposal review

I ran `git diff -- docs/milestones.md` and `git diff --check -- docs/milestones.md`. The diff added only the proposed GPS section and the whitespace check passed.

A Python comparison against `git show d95c164:docs/milestones.md` confirmed that removing the proposal up to the M3 exit paragraph restores the original text exactly. The proposal falls under M3.6 and preserves the existing exit criteria.

I checked the text against duplicate names, an unreachable destination, a wrong turn across a tile boundary and an offline restart. It calls for disambiguation, coverage and routing feedback, recalculation and offline tests. The driver gets coordinate lookup, maneuver instructions and remaining distance. Traffic-aware arrival estimates wait for M5. No blocking gaps found in scope. Runtime behavior remains untested because this change is a proposal.
