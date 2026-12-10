---
name: preflight-engineering-review
description: Run a multi-subagent engineering review for code, deployment, infrastructure, and distributed systems bugs plus simplicity and polish only when the user explicitly invokes $preflight-engineering-review. Inspect the intended Git diff, apply simple scoped fixes for major findings, and continue with Git writes authorized by the invocation without requiring follow-up approval. Never activate for an ordinary commit, push, or pull-request request.
---

# Preflight Engineering Review

Use this workflow only when the user explicitly invokes `$preflight-engineering-review`. Do not activate it merely because the user asks to commit, push, publish, or update a PR.

Pause any Git write named in the explicit invocation until this review completes. The invocation authorizes the review, the simplest safe fixes for major findings, and any Git write it explicitly requests. Do not require follow-up approval after the review or after an authorized fix. If the invocation requests only a review, apply authorized fixes and report the result without performing a Git write.

## Establish the review scope

1. Read the applicable repository and directory instructions (including deploy-coupling or subsystem review rules when present) and inspect `git status`, the current branch, its upstream, and the relevant staged, unstaged, untracked, and commit-range diffs.
2. Determine exactly what would be committed or pushed. If the requested write's contents are materially ambiguous, resolve that ambiguity before reviewing.
3. Record the reviewed state, including `HEAD`, the intended base or upstream, status, and the full intended diff. A material change after review invalidates the result.
4. Tell the user that the preflight review is running before the requested write.

Use the PR's stated goals, or the user's intended change when no PR exists, to scope the review and requested fixes.

Do not stage, commit, push, create or update a PR, or mutate remote state during this phase.

## Run independent reviews

Launch at least three read-only subagents in parallel (use four when the change touches both security-sensitive surfaces and deployment, infrastructure, or distributed systems). Give each reviewer the repository path, applicable instructions, PR goals, reviewed base and head, and raw diff scope. Include the scope guidance, the simplicity standard, and rules for separate PR suggestions in each reviewer's task. Do not give them another reviewer's conclusions. Adapt the roles to the change when useful, while covering these areas:

- **Code bugs and correctness**: logic errors, edge cases, boundary and null or empty handling, invalid state transitions, broken invariants, error handling and silent failures, data integrity, resource lifetimes and leaks, local concurrency (races, deadlocks, lock ordering), API and caller-callee contracts, and regressions.
- **Deployment, infrastructure, and distributed systems**:
  - Deployment and rollout bugs: mixed-version compatibility across independently deployed services, workers, proxies, and clients (`merged != deployed`), failure under producer-first rollout, consumer-first rollout, or rollback, in-flight requests, jobs, or workflows during deploy, database and wire-schema migration hazards (locks, non-additive or destructive changes, default and backfill order), and ordering for feature flags, config, secrets, env vars, queues, and routes.
  - Distributed systems bugs: non-idempotent operations under retries or at-least-once delivery, duplicate execution, retry amplification and thundering herds, missing or mismatched timeouts and deadline propagation, partial failure across network or storage boundaries, out-of-order or replayed events, stale reads or writes and lost updates (locking, fencing, optimistic concurrency, conflict tokens, lease expiry), backpressure, unbounded fanout, hot keys, and poison-pill or dead-letter handling.
  - Infrastructure and runtime config bugs: IaC, orchestration, container, CI, and autoscaling config (target environment, resource requests and limits, scaling bounds or pause states, probes, selectors, networking, IAM and permissions), connection pools and quotas, and observability or alert logic (queries, tags, evaluation windows, missing-data behavior).
- **Simplicity, design, and verification**: optimize for the simplest solution that solves the actual problem. Flag overcomplication, unnecessary abstractions, wrappers, indirection, extra state or coordination, speculative flexibility, unused configuration knobs, and custom code where an existing helper or primitive fits. Also review missing or weak tests, readability, repository conventions, and run the self-contained polish pass below.
- **Security**: trust boundaries, authentication and authorization, secrets and sensitive data, input validation, and dependency or supply-chain risk. Keep this reviewer independent when the diff touches security-relevant surfaces.

Use Google's [What to look for in a code review](https://google.github.io/eng-practices/review/reviewer/looking-for.html) as the shared review standard, paired with a strong bias toward simple solutions. Start with the change's design, intended behavior, system and deploy boundaries, and whether a simpler direct approach achieves the same goal before reviewing line-level details. Review every human-written changed line and enough surrounding code, callers, schemas, and config to understand real runtime behavior. Trace failure modes across process, deploy, and network boundaries whenever the change touches services, jobs, storage, queues, or infrastructure.

Do not overcomplicate recommendations. Never propose speculative abstractions, extra layers, configuration knobs, or defensive fallbacks for unreachable states. Every bug finding must trace to a realistic, reachable failure mode, and every simplification must preserve required behavior and safety. Check that tests can fail for relevant defects and names communicate purpose. Confirm that comments explain non-obvious reasons and documentation matches changed behavior. Apply repository conventions. Exercise user-facing behavior when practical. Treat a personal style preference as non-blocking unless a repository rule supports it.

Require each reviewer to inspect evidence directly and return only actionable findings. Each finding must identify whether it belongs in the current PR or a separate PR and include severity, file and line when available, concrete impact, evidence or failure scenario (for rollout bugs, state what breaks under producer-first, consumer-first, or rollback), and the simplest practical fix. A reviewer with no findings must say so explicitly.

For the polish pass, read each changed source, test, and documentation file in full. Run three checks:

1. Find production code that can reuse an existing helper or standard primitive, or drop copied branches, redundant guards or work, needless wrappers, extra indirection, or speculative flexibility without changing behavior.
2. Inspect only newly added tests for assertions that cannot catch a plausible regression, implementation mirrors, and repeated cases that can share a table without losing coverage. Protect pre-existing regression tests.
3. Find narration, obsolete history, and filler in comments or changed technical prose. Preserve public contracts, non-obvious rationale, and the author's meaning.

Report only concrete behavior-preserving improvements with a focused check. Keep bug findings and design simplifications separate from cosmetic polish, and say when a polish check has no findings.

If subagent delegation is unavailable or a reviewer fails before producing a result, report that the preflight is incomplete and do not perform the write. Do not silently replace an independent review with another primary-agent pass.

The primary agent must also inspect the complete diff and run the narrowest useful non-destructive checks. Do not silently update snapshots, fixtures, or baselines. Ask for any permission required by the environment rather than skipping an important check.

## Consolidate and remediate

Wait for every reviewer. Verify their claims against the code and config, deduplicate overlapping findings, and discard unsupported speculation or overengineered suggestions. Rank retained findings as:

- P0: unsafe to ship, immediate severe impact (outage, data loss or corruption, broken rollout or rollback, critical security flaw)
- P1: likely code, deployment, infrastructure, distributed systems, or security bug with major functional or operational impact
- P2: meaningful bug, regression risk, missing critical coverage, or substantial unnecessary complexity in the PR's new code
- P3: worthwhile low-risk simplification, polish, or minor improvement

You may flag unrelated issues or improvements that belong in other PRs. Label each `Separate PR` in the review report and explain why it is outside this PR's goals. Leave the decision to pursue it to the author, and do not automatically fix it or use it to block the current PR. Bugs or avoidable complexity introduced by the change belong in the current PR.

Use engineering judgment to decide the gate without asking the user to approve the report. Automatically fix each P0 or P1 finding for the current PR when a clear, scoped, and safe fix is available. Also apply clear, small, safe fixes for verified P2 bugs and obvious overcomplication introduced by the PR when they stay strictly within the PR's goals and preserve intended behavior. Do not block the write on P2 or P3 findings that remain non-critical or would require a broader redesign.

Optimize every fix for simplicity. Fix the root cause directly at the responsible layer. Prefer simplifying or removing unnecessary code, state, or indirection over layering guards, flags, wrappers, or workarounds on top. Do not add complexity for hypothetical edge cases or change unrelated behavior.

Treat cosmetic polish findings as P3 unless they reveal a substantive defect or major overcomplication. Report them without blocking the write. If the invocation explicitly asks for polish fixes, apply only clear, scoped, behavior-preserving changes, then run focused checks and repeat review of the affected code.

After applying fixes, validate them with focused checks and run a focused repeat review of the affected concerns whenever a fix addresses a P0 or P1 finding or changes non-trivial behavior. Continue until no P0 or P1 finding for the current PR remains or a genuine blocker requires the user. Do not require another user response solely because an authorized fix changed the diff.

Block a requested write only when the review is incomplete, the reviewed state remains unsafe, or a fix requires a product decision, material scope expansion, or authority not granted by the invocation. Explain the blocker and the decision or authorization needed.

Prepare one concise final report with:

1. the reviewed scope and checks run
2. findings for the current PR in priority order, with locations, failure modes, and fixes (including any simpler design alternative worth considering), followed by suggestions labeled `Separate PR`
3. disagreements, uncertainty, and reviewers that found nothing
4. the disposition of each retained finding and the recommended path forward
5. `Gate status: passed.` or `Gate status: blocked: <reason>.`

## Perform the authorized write

If the gate passes, recheck that the reviewed state is unchanged, run any final required validation, and perform only the Git write explicitly authorized by the invocation. A commit request does not authorize a push, and a push request does not authorize committing unrelated changes.

If the reviewed state changes for another reason, explain that the review is stale and rerun it before writing. Never claim the gate passed merely because subagents completed.
