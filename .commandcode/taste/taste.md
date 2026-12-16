# Taste

- Prefers large data tables (spell ID lists, school masks) pulled out of the main addon file into their own dedicated file so they are easier to work on. Confidence: 0.8
- Expects client APIs to be verified against every supported WoW client flavor (Retail / Classic / TBC-Classic Anniversary / Forever), not just the one available via the API tooling: check the local `wow-ui-source` checkout's branches (e.g. `origin/classic_anniversary`) before relying on a function being present, and never let a change for one client (e.g. Forever) break another. Confidence: 0.8
- Expects `AGENTS.md` to be kept in sync with the code, version, and project conventions whenever they change. Confidence: 0.85
- Expects TOC `## Interface:` lines to list only the current interface version — for TBC, `20506` only — and not older interface numbers as fallbacks. Confidence: 0.85
- Expects the documentation (README and CHANGELOG) to be updated for every shipped behavior change, with the changelog finished — covering everything shipped — before committing, and commit messages written as detailed, enterprise-grade summaries covering all the work done, not a brief one-liner. Confidence: 0.8
