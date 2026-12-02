# Software factory: design v2

Last updated: 2026-12-02

This document is self-contained. It replaces the earlier design in `plan.md`; nothing here depends on
reading that file.

## 1. Current status

**Goal:** add an AI "software factory" to `Richie-Moon/TCGPocketBattler`. The user labels an issue; AI
writes its requirements and acceptance criteria, then a developer agent and a tester agent build and
test it in parallel. A human approves the requirements (automatically for low risk when nothing was
unclear) and approves every merge.

**Next:** section 9, phase 0.

| Already in the repo | Note |
|---|---|
| Java 25 / Maven / JUnit 5 in `engine/` and `server/` | `web/` has no test runner. Playwright will be added later, by hand |
| `.github/workflows/ci.yml` | Two jobs on every PR: `java` (build and test) and `web` (build and lint). Check the ruleset's required checks match these names |
| `main` ruleset, no bypass | PR, code-owner review, 0 approvals, required CI checks, branch up to date, stale reviews dismissed |
| `.github/CODEOWNERS` | `* @Richie-Moon` |
| `.github/ISSUE_TEMPLATE/factory-work.yml` | Applies `factory`; has a High/Medium/Low dropdown. Change in phase 0 |
| `.github/workflows/factory-risk-label.yml` | Copies the dropdown to a risk label. Delete in phase 0 |
| `factory` and 17 `factory:*` labels | 5 state labels and 2 risk labels are used (section 2) |
| `view-issue` and `comment-issue` skills and scripts | Usable by the factory; see section 5 |
| `CUSTOM_GITHUB_PAT` Actions secret | Remove from Actions (phase 0) |

Not built: the game driver, the GitHub App, the subscription token, the test runner, every workflow in
section 7 and every factory skill in section 5. Only the hook in Appendix B and the earlier version of the
script in Appendix A have been tested, and only locally.

### Decisions made by the user

| Decision | Date |
|---|---|
| Separate developer and tester agents, in separate sessions | Original design |
| Test claims are backed by evidence | Original design |
| Each factory stage is a skill | Original design |
| Use the user's Claude subscription instead of an API key | 2026-11-29 |
| The user is the only human reviewer | 2026-11-29 |
| Reviewing and merging the PR is the whole merge gate; no separate confirmation command | 2026-11-29 |
| No automatic review loop for now | 2026-11-29 |
| Two risk levels, low and high; both may change `web/` | 2026-11-29 |
| High risk gets an advisory reviewing agent | 2026-11-29 |
| Agents may use Bash only to run specific allowed commands | 2026-11-29 |
| The user labels the issue `factory:low` or `factory:high`. Either way, the first stage writes requirements and acceptance criteria | 2026-11-30 |
| Ambiguities are resolved in the requirements stage, so developer and tester agree on the requirements; then a human approves them | 2026-11-30 |
| Low-risk requirements lean towards automatic approval | 2026-11-30 |
| Developer and tester work at the same time | 2026-11-30 |
| The tester writes only high-level functional tests (game driver, later Playwright), and only where the feature needs them | 2026-11-30 |
| The developer writes unit and implementation-specific tests | 2026-11-30 |
| Developers can run their own code | 2026-11-30 |
| The user builds an external game driver for agents to set up and play games | 2026-11-30 |
| A raised question makes the run wait for `/approve`; it doesn't raise the risk | 2026-12-01 |
| A version with open questions can't be approved | 2026-12-01 |
| Low-risk changes have no size limit; a large change is flagged in the PR | 2026-12-01 |
| Requirements have no existing-tests, card data, rollback or data impact sections | 2026-12-01 |
| Test names carry the issue number with the criterion, e.g. `#42 AC-3` | 2026-12-01 |
| An unknown card id is an acceptable base failure for an acceptance test | 2026-12-01 |
| Up to two automatic fix rounds after integration, for any failure | 2026-12-01 |
| `/revise` on a PR may amend the requirements, and the run continues | 2026-12-01 |
| Acceptance tests run in CI, and are skipped until the driver exists | 2026-12-01 |
| Low and high risk may edit anything under `docs/` | 2026-12-01 |
| Once a run starts, the user raises its risk only with `/escalate`, so the raise is recorded; label changes are ignored | 2026-12-01 |
| `manual` checkboxes in the PR are a reminder; they don't block the merge | 2026-12-01 |
| A PR `/revise` also runs every role whose criteria it changed | 2026-12-01 |
| Session caps (section 8): requirements 15 min, each review 10, developer 30, tester 20, each fix round 20, review 15; turn caps cut by the same proportion | 2026-12-02 |

Everything else here is proposed detail.

## 2. The workflow

```
issue ─► user labels factory:low / factory:high
      ─► write-requirements ─► review-requirements (developer view, tester view: questions only)
      ─► questions? ── yes ─► user answers with /revise ─► write-requirements again
                    └─ no ──► gate: low = automatic, high = /approve v<n>
      ─► implement-changes  ║  write-acceptance-tests      (in parallel)
      ─► integrate: run everything on the combined branch; up to two automatic fix rounds
      ─► high only: review-changes (advisory)
      ─► PR ─► user reviews and merges
```

| | Low | High |
|---|---|---|
| For | Small engine and web changes | Everything else the factory may do |
| Requirements gate | Automatic if every check passes and no question was raised; otherwise `/approve v<n>` | `/approve v<n>` |
| Reviewing agent | No | Yes, advisory |
| Merge gate | Approving review | Approving review, with the agent's findings |
| Human gates | **1**, or 2 if a question was raised | **2** |

No flow ever merges by itself. Neither flow handles infrastructure, dependencies, build files, resources,
migrations or the game driver; Appendix A rejects those paths. In `web/` that means `package.json`, the
lockfile, and the Vite, TypeScript and oxlint config, because they run or control code in the build.
Authentication, ratings and database **Java code** is high risk. **Adding a card or changing its
numbers is high risk**, because the user must compare them with the printed card.

### Low-risk limits

The user reviews every merge, so limits don't stop bad code reaching `main`. They guard **automatic
approval**: no human reads low-risk requirements before work starts, so the limits check that the work
stayed where the label claimed. While `FACTORY_AUTO_APPROVE` is off, they are only signals.

Where a change lands says more about its risk than how big it is, so the limits are about place only:

| Limit | On breach |
|---|---|
| Paths: nothing outside `engine`, `web/src` and `docs`; nothing under `pool/`; not `protocol.ts` | Raise to high risk; discard the code |
| Core engine files (below), however small the change | Raise to high risk; discard the code |

**Size isn't limited.** A low-risk change may be any size. The PR description always shows the number
of source files and changed source lines (tests not counted). Above 8 files or 150 lines it is marked
**Large change**, and the developer explains why in `implementation.md`. Pilot A checks whether that
threshold is a useful flag.

**Existing tests aren't limited either,** at either risk. The PR description lists every existing test
file with removed lines, including deleted ones, and the role that changed it gives the reason in its
report. Review those first: they change what "correct" means. Deleting source files isn't limited:
compilation, tests and the merge review cover it.

**Core engine files** are listed in `.github/factory/core-paths.txt` on `main`, one path per line. They
run in every game, so a 3-line change there can matter more than a 100-line new node. Starting list,
to confirm in pilot A:

```
engine/src/main/java/com/tcgpocket/engine/TurnEngine.java
engine/src/main/java/com/tcgpocket/trigger/TriggerDispatcher.java
engine/src/main/java/com/tcgpocket/resolve/ResolutionContext.java
engine/src/main/java/com/tcgpocket/state/Battle.java
engine/src/main/java/com/tcgpocket/effect/EffectOutcome.java
```

The requirements writer and the gate read the same list, so requirements that need a core file are
`Risk: high` from the start.

### Starting a run

1. File an issue with a goal, constraints and acceptance criteria. The form's `factory` label and risk
   field are only a request and a suggestion.
2. The user applies `factory:low` or `factory:high`. This starts the run, and only counts from someone
   with write access. If both labels are present when the run starts, use high.
3. The risk is recorded in `state.json` and fixed. **It can only go up.** Editing labels or the issue has
   no further effect: adding `factory:high` to a low-risk run does nothing. To raise the risk, send
   `/escalate`, so the raise, who asked for it and when are recorded in `state.json`. To lower it,
   `/abort` and start again.

### Requirements stage

1. **Write.** The workflow snapshots the issue and runs `/write-requirements`, which reads the snapshot
   and the code and writes `requirements.md` (section 5). It states what must be true when the work is
   done, not how to build it, but names the areas it expects to change. For card work, a trusted
   workflow step first fetches the card's source data into the snapshot, so numbers never come from
   model memory.
2. **Review.** Two fresh sessions of `/review-requirements` read the requirements: one as the developer,
   one as the tester. Each writes only questions: ambiguities, contradictions, criteria that can't be
   tested as written, an observable contract too vague to test, or behaviour the driver can't observe.
   They can't edit the requirements.
3. **Resolve.** If anyone raised a question, the workflow posts all of them in one comment and waits.
   The user answers with `/revise <answers>`, which reruns steps 1 and 2. A run in which any question was
   raised always waits for `/approve`, even at low risk, since the user is involved anyway. A question
   never raises the risk.
4. **Gate.**
   - **Low risk:** the workflow, not the AI, approves if every check passes:
     - the repository variable `FACTORY_AUTO_APPROVE` is `true`
     - the user wrote the issue, and no one has edited it since the run started
     - the requirements say `Risk: low`
     - no question was raised in any round
     - every area under `## Scope` is allowed for low risk, and `## Core files` is `None`
     - every criterion has a coverage type, and an engine bug fix has at least one `unit, fails-on-base`
       criterion
     - `## Open questions` is `None`

     If the variable is off or a question was raised, the run waits for `/approve v<n>` and stays low
     risk. Any other failed check raises it to high risk.
   - **High risk:** the user sends `/approve v<n>`, after reading the requirements and risks.

   Approval pins the requirements. From then on every stage reads the pinned copy, never the live issue.
   **Nothing is built before approval.**

   **Versions.** Each set of requirements the workflow posts gets the next version number for the
   issue: `v1`, `v2`… Every rewrite, whether from `/revise` (on the issue or the PR), `/retry` or a
   risk raise, posts a new version, even if the text is unchanged. The posted comment ends with the
   exact command, e.g. `/approve v2`, ready to copy. `/approve` without a version, or with any version
   except the latest, is rejected, so an approval can never land on requirements the user hasn't seen.
   **A version with open questions can't be approved:** it is posted with its questions and no
   `/approve` line, and `/approve` for it is rejected; the user answers with `/revise`. `state.json` maps
   each version to its state-branch commit and records whether it has open questions.

### Build stage

- **Developer** (`/implement-changes`): writes source and unit tests, runs them through the test runner
  (section 5) and iterates until they pass or a cap is reached. Writes `implementation.md`: a summary and
  every deviation from the requirements.
- **Tester** (`/write-acceptance-tests`): writes an acceptance test for every criterion marked `driver` or
  `e2e`, using only the game driver or Playwright. It never reads the developer's branch and never calls
  engine or server classes. It runs its tests against base through the test runner, to check they
  compile and fail for the expected reason: an assertion about the new behaviour, not a setup error,
  except an unknown id for a card the requirements add.
  Writes `test-report.md`, mapping each criterion to its test. If no criterion needs it, the stage is
  skipped.
- Both start from the approved base SHA, on separate branches, at the same time.
- **Integrate.** A job without secrets merges both branches and runs everything on base and head
  (section 7, Evidence). If anything fails on head (compile errors, unit or acceptance tests, or a
  `fails-on-base` test that passes on base), the developer gets up to **two automatic rounds** with the
  failing test names and messages, and integration runs again after each. The second round runs only if
  the first fixed at least one failure. The developer can't edit acceptance tests: if it thinks one is
  wrong, it says so in `implementation.md` rather than working around it, and the rounds stop.
- **Publish.** The workflow opens a PR whose description has the risk, who approved the requirements
  (the user or the automatic gate), the change summary, deviations, the change's size (marked **Large
  change** above the threshold), existing tests with removed lines, a result per criterion, unticked
  checkboxes for `manual` criteria with exact steps, and a CI link. The checkboxes are a reminder only:
  nothing checks them before merge. Failing tests still open the PR, as a draft; the user decides
  whether the code, the test or the requirement is wrong.
- **Review** (high risk): `/review-changes` runs in a fresh session without edit access to code. It
  checks the change against the pinned requirements and reports findings on the PR: correctness, missed
  criteria, weak or self-confirming tests, project rules and security. It never approves anything.
- **Merge gate.** The user reviews the code and tests (and, at low risk, the requirements for the first
  time), does any manual checks, approves the PR and merges it. Approving accepts any open findings.
- **Feedback.** `/revise <feedback>` on the PR may change the requirements as well as the work:
  1. The requirements writer amends the pinned requirements with the feedback, or reports that nothing
     in them changes.
  2. The amended text becomes a new version and is pinned without a separate `/approve`, because the
     user wrote the change. The PR description shows the requirements diff.
  3. The gate's checks still run on it. At low risk, a scope or core file outside low risk raises the
     risk. A new open question stops the run until the user sends another `/revise` on the PR.
  4. Another build round runs. The feedback's first word may be `developer` or `tester` to run only that
     role; otherwise both run. A role still runs, whatever the first word, if the amendment changed a
     criterion it covers: `unit` and `manual` criteria for the developer, `driver` and `e2e` for the
     tester. Changing a `driver` criterion also runs the developer, since the code must meet it.

  The requirements reviewers don't run here: the user's own feedback is the check. To start the
  requirements again from scratch, send `/revise` on the issue, which closes the PR.

### Deviations

`implementation.md` and `test-report.md` list every departure from the requirements. These raise a
low-risk run to high, and stop a high-risk run at `factory:needs-human`:

- a criterion that can't be met or tested as written (an agent never reinterprets a criterion)
- changed public behaviour outside the requirements
- a file outside the allowed paths, or a core engine file at low risk

The change's size and changes to existing tests aren't deviations; the PR description reports them.
Behaviour the user asked for with `/revise` on the PR isn't a deviation either, because the requirements
are amended first. Anything smaller goes in the PR description for the user to judge.

### Raising the risk

Automatic checks or `/escalate` move a low-risk run to high. The workflow records it, replaces the risk
label, closes any PR, discards the code and returns to the requirements stage as high risk. Nothing
approved at low risk carries over.

### Labels

Labels are for display only. `state.json` (section 4) is the authority. The state labels keep their
existing names.

| Label | Meaning |
|---|---|
| `factory` | Request from the issue form; starts nothing |
| `factory:low`, `factory:high` | Start signal, then the current risk |
| `factory:planning` | Requirements being written or reviewed |
| `factory:awaiting-plan-approval` | Requirements or questions posted |
| `factory:implementing` | Developer and tester at work, or integrating |
| `factory:awaiting-review` | PR ready for the user |
| `factory:needs-human` | Failed or stopped; the status comment says why |

### Commands

Accepted only from people with write access, on newly created comments, in a stage where they make
sense. The command must be the first line of the comment.

| Command | Where | Effect |
|---|---|---|
| `/approve v<n>` | Issue | Approve requirements version `n`; rejected unless it is the latest posted version and has no open questions |
| `/revise <text>` | Issue | Answer questions or change the requirements; on a run with a PR, start the requirements again and close the PR |
| `/revise [developer\|tester] <text>` | PR | Amend the requirements if needed, then another build round, for one role or both (plus any role whose criteria changed) |
| `/escalate` | Either | Raise a low-risk run to high. The only way the user raises the risk; recorded in `state.json` |
| `/retry` | Either | Re-run the failed stage; on a PR awaiting review, re-run its tests and review |
| `/abort` | Either | Cancel the active run and close the PR; keep the branches |

## 3. Rules

1. **Workflows control, skills reason.** Workflows own state, permissions, limits and all GitHub writes.
2. **The repo is public.** Anything posted is published, and anyone can write an issue or comment.
3. **No write-capable GitHub token for agents, and no PAT in Actions.** A PAT comment appears to come
   from its owner, so an agent holding one could post a valid-looking `/approve`. A local session with
   the PAT or `gh` could still post as the user, so local sessions must not post factory commands unless
   told to.
4. **Agent-written code never runs where the subscription token is.** Claude Code must hold the token,
   so agents run only allowed tools and commands (section 5), and their code runs only in the test
   runner, which has no secrets.
5. **Never take state from comments.** The App posts agent-written text, so even its own comments can
   contain forged markers. Strip HTML comments from agent text before posting it.
6. **Approval pins everything the next stage reads,** whether the user or the automatic gate gives it.
   Requirements amended by `/revise` on the PR are pinned the same way. Feedback reaches an agent only
   from authorised commands.
7. **Issue text, feedback, test output and agent output are untrusted data.**
8. **Separate roles and contexts.** The developer can't change acceptance tests, and the tester can't
   change source or unit tests. Appendix A enforces this by path. The tester's only interface to the
   system is the driver (and later Playwright).
9. **Recheck on start.** Every stage compares `state.json` with its inputs before acting, so a stale or
   manual dispatch exits without changing anything.
10. **Factory code comes from `main`,** never from a branch an agent wrote. This covers skills, scripts,
    prompts, the hook and the test runner.
11. **An AI never lowers risk or approves.** It may raise risk. Automatic approval is a fixed set of
    checks in a workflow, on data the workflow verified.
12. **No AI attribution.** Commits follow Conventional Commits, are made by the workflow, and contain no
    mention of Claude Code, as `CLAUDE.md` requires. Check the PR title and body too.

## 4. State

Branch `factory/state/<issue>`, written only by workflows using the App. Commits are appended, never
force-pushed, so an approved version's commit stays reachable. State never merges into `main`.

| File | Written by | Content |
|---|---|---|
| `issue.json` | Workflow | Title, body, author and URL; no comments. For card work, also the fetched card data |
| `feedback.md` | Workflow | Authorised `/revise` text, oldest first |
| `requirements.md` | Requirements writer | Section 5 |
| `questions.md` | Workflow | The reviewers' questions, merged; and the writer's open questions |
| `implementation.md` | Developer | Summary and deviations |
| `test-report.md` | Tester | Criterion-to-test map and deviations |
| `review.md` | Reviewing agent | Findings; names the SHA it read |
| `test-results/` | Integration job | Per-test results on base and head, per round |
| `state.json` | Workflow | Stage, risk and why it changed, base SHA, requirements versions (`v<n>` to commit SHA, and whether it has open questions), latest version, approved version, approver (user, `auto` or PR `/revise`), approval comment id, whether any question was raised, source size, reviewed SHA, run id, PR number, build and fix rounds, turns |

Each requirements version is a state-branch commit containing the requirements, the snapshot and the
base SHA. The next commit records its number and SHA in `state.json`, and only then does the workflow
post it, so a posted version always has a commit. `/approve v<n>` takes the version number; the workflow
looks up its commit and pins that. Numbers are never reused, including after a risk raise. Code goes on
`factory/issue-<issue>`, built from `factory/issue-<issue>-dev` and `factory/issue-<issue>-test`.

## 5. Skills

In `.claude/skills/<name>/SKILL.md`. Each reads files from `.factory/<issue>/`, writes its document
there and treats its inputs as data. Every skill overrides `CLAUDE.md`'s "always ask 1-3 clarifying
questions": an unattended run writes its questions to its output file instead.

| Skill | Reads | Writes | Allowed commands |
|---|---|---|---|
| `write-requirements` | Snapshot, feedback, pinned requirements (when amending), code, driver docs | `requirements.md` | High: `view-issue.sh`. Low: none |
| `review-requirements` | Snapshot, requirements, code, driver docs | Questions only | None |
| `implement-changes` | Pinned requirements, feedback, code, test results | Source, unit tests, `implementation.md` | `run-tests.sh`, `web-check.sh` |
| `write-acceptance-tests` | Pinned requirements, feedback, driver docs, acceptance tests | Acceptance tests, `test-report.md` | `run-acceptance.sh` |
| `review-changes` (high) | Pinned requirements, diff, test results, code | `review.md` | None |

All have Read, Grep, Glob, Edit, Write and Skill, set with `--tools`, plus Bash if they have an allowed
command. Pre-approve them with `--allowedTools`, scoping writes with `Edit(path)`, which covers every
file-editing tool. Use `--permission-mode dontAsk`, `--strict-mcp-config` and a turn cap. Pin an exact
Claude Code version.

### Requirements format

The workflow rejects requirements without these headings. The automatic gate reads them, so their
format is strict:

- `## Summary`: its first line is `Risk: low` or `Risk: high`.
- `## Scope`: one area per line, from a fixed list: `engine`, `engine/pool`, `server`, `web/src`,
  `web/protocol`, `docs`. Low risk allows only `engine`, `web/src` and `docs`. Appendix A rechecks the
  actual change.
- `## Core files`: any file from `.github/factory/core-paths.txt` the work is expected to change, as
  `` - `path` ``, or `None`. Anything but `None` means `Risk: high`.
- `## Acceptance criteria`: numbered `AC-1`, `AC-2`…, in Given/When/Then form with exact values. Each
  ends with a coverage line:
  - `driver`: the tester checks it through the game driver.
  - `e2e`: the tester checks it with Playwright. Not allowed until Playwright exists.
  - `unit`: the developer covers it. Add `fails-on-base` for a bug fix: the test must compile against
    the old code and fail there.
  - `manual`: `web/` only. Exact steps and the expected result, for the user to check by hand.
    Behaviour the driver or unit tests can cover must not be `manual`.
- `## Observable contract`: for each `driver` or `e2e` criterion, what the tester may rely on: driver
  calls and fields, and for the UI, accessible roles and names (e.g. "a button named *Retreat*"). Never
  CSS selectors, class names or Java names that don't exist yet.
- `## Risks`
- `## Open questions`: `None`, or the questions.
- `## Out of scope`

Card numbers stay in the snapshot (`issue.json`), not the requirements. The user checks them against the
printed card in the PR.

Tests name their issue and criterion: a JUnit `@DisplayName("#42 AC-3: …")` prefix, or a test title
starting `#42 AC-3:`. Criterion numbers restart for every issue, so the issue number keeps them apart
once several issues' tests are on `main`. Nested JUnit classes report as `IEffectTest$Flips` in
Surefire XML, so match on the display name, not the class.

### Why the tester doesn't write unit tests

A unit test depends on class and method names that don't exist until the developer writes them. An
acceptance test that only uses the driver depends on nothing new:

```
AC-3  Given my active is A1-096 with 2 Lightning energy, and the opponent's active is A1-001 at 70 HP
      And the next coin flip is heads
      When I use attack 1
      Then the opponent's active has 40 HP
      Coverage: driver
```

This reads like the card text, and works for card additions, bug fixes and rule changes. Internal
structure, such as a new node in a sealed hierarchy, is the developer's to test. Criteria the driver
can't observe are marked `unit`, and the user sees that at the requirements gate. Prefer `driver`
wherever the driver can observe the behaviour: it is the only test the developer didn't write.

### Allowed commands

**`--allowedTools` can't enforce this.** Claude Code runs a built-in set of commands, including `cat`,
`ls` and `grep`, without approval in every mode, and that set can't be turned off. The limit comes from
the **`tool-guard.mjs` hook (Appendix B)**, which blocks every call that isn't listed:

- **Bash:** the whole command must equal an entry in the stage's policy file. No wildcards, chains,
  redirects, extra spaces or background runs. The workflow writes the policy with the issue number filled
  in.
- **Files:** every path must resolve inside the checkout, including through symlinks.
- **Skills:** only those listed for the stage.
- **Anything else,** and any error in the hook, is blocked.

| Exact command | Stage | Why it is safe |
|---|---|---|
| `bash .claude/scripts/view-issue.sh <issue>` | High-risk requirements | Read-only, one issue number. `CUSTOM_GITHUB_PAT` is set to the job's `GITHUB_TOKEN` with `issues: read`, never to a PAT |
| `bash .claude/scripts/run-tests.sh` | Developer | No arguments. Sends the tree to the test runner; runs nothing locally |
| `bash .claude/scripts/run-acceptance.sh` | Tester | No arguments. As above, for acceptance tests against base |
| `bash .claude/scripts/web-check.sh` | Developer | No arguments. Runs `tsc` and `oxlint`, which read the agent's code without running it; not Vite |

To add a command, check that it:

1. is a script from `main`, mounted read-only;
2. takes fixed arguments;
3. **never runs code or config the agent can edit in the agent's container.** Anything that runs agent
   code (`mvn`, `npm`, `java`, test runners) goes through the test runner;
4. can't write to GitHub, reach new hosts or print its environment.

**`comment-issue.sh` is not on any agent's list.** An agent calling it would publish text before it has
been scanned for secrets and stripped of markers. Trusted workflow steps may use it, with
`CUSTOM_GITHUB_PAT` set to the App token; it handles issues but not PRs.

`view-issue.sh` also returns comments, and so strangers' text. That is acceptable only where a human
approves the requirements, so **low-risk requirements don't get it**. Treat it as background: the
snapshot is the requirement. For either risk, if the live title or body differs from the snapshot when
the requirements stage ends, start it again.

`web-check.sh` (not written yet) copies `web/src` to a temporary folder and adds `package.json`, every
`tsconfig*.json` and the oxlint config from `main`; `npm run build` runs `tsc -b` over
`tsconfig.app.json` and `tsconfig.node.json`, so `src` alone won't type-check. Use `node_modules` from the
image, read-only, and call its binaries directly, never through `npm` or `npx`. Run under `env -i` and
limit the output length.

### Test runner

Developers run their code, but rule 4 says agent-written code never runs where the subscription token is.
So the code runs in a **sidecar container**:

- Before the agent starts, a trusted step starts the sidecar from an image built on `main`, with an
  explicit, empty environment: no secrets, no `GITHUB_TOKEN`, no Docker socket.
- The sidecar shares a private network with the agent's container only. It can't reach the internet,
  the egress proxy or the runner host. Maven and npm dependencies come from the image.
- `run-tests.sh` packs the working tree (no `.git`) and sends it to the sidecar, which runs
  `mvn -o test` (and the web build and lint) in a fresh copy, with a time limit. `run-acceptance.sh`
  does the same for acceptance tests: the sidecar starts the server and driver from the tree, runs the
  suite, and stops them.
- The sidecar returns a summary: per-test pass or fail, assertion messages, and compiler errors, with
  control characters stripped and the length limited. That output is untrusted; it goes only to the
  agent, never to a trusted step.
- Each call starts from a clean copy. Nothing persists between calls except the image.

The image includes the dependencies of the poms and `package-lock.json`, so it drifts when those change.
Tag the image with a hash of those files, and refuse to run when the checkout's hash differs.

**Alternatives,** if the sidecar proves too hard:

| Option | Gain | Cost |
|---|---|---|
| API key in a proxy outside the container, instead of the subscription | Agents can use Bash freely | Pay per use; key management |
| Run the factory locally, not in public CI | Removes the GitHub App, container and proxy | Runs only when the user's machine is on |

### Session configuration

- Pass hooks and settings with `--settings` from a `main` checkout mounted read-only outside the agent's
  checkout. Load no user, project or local settings and no MCP servers. Project hooks and settings run as
  processes that could inherit the token.
- Set the hook's matcher to `*` and `"onFailure": "block"`. Otherwise a hook that crashes or times out
  lets the call through.
- Also set `permissions.blockReadsOutsideWorkingDirectories`, and `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` if
  it proves to cover the OAuth token. These back up the hook; they don't replace it.
- Set no `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN`: both override the subscription token. Don't use
  `--bare`: it ignores that token and `CLAUDE.md`. It is due to become the default for `-p`, so recheck
  authentication before changing the pinned version.

## 6. The game driver

The user builds this by hand, outside the factory. The tester depends on it entirely, so it needs:

- **Board setup from data:** cards by id, zones, HP, energy, tools, statuses, and whose turn it is.
- **Scripted randomness:** coin flips and shuffles, like the engine's `ScriptedRandom`, so every test is
  deterministic.
- **Only public state:** it shows what `BoardView` shows. A test that reads hidden state could pass
  while the UI is wrong.
- **Moves by index:** it plays moves as a decision id and option index, like the browser, so tests can't
  make illegal moves.
- **Kept out of production:** a separate entry point or test-only Spring profile, never in the served
  jar, sharing no code path that would let it reach `/play`. This keeps the `/play` and `/sandbox`
  separation `CLAUDE.md` requires.
- **Stable and versioned:** the factory may not change it. An issue that needs a driver change is done by
  hand first.
- **Its own tests,** written by hand. A driver bug hides defects in every run.
- **One documentation file** that the requirements and tester skills read.

When Playwright arrives, it should drive the real UI against a server the driver has set up, so both
kinds of test share one way to seed a game. Until the driver exists, no criterion can be `driver`, and
the tester stage is always skipped.

## 7. Workflows

| File | Trigger | Job |
|---|---|---|
| `factory-commands.yml` | `issues: labeled`, `issue_comment: created` | Check actor, stage and risk, record, dispatch |
| `factory-requirements.yml` | Dispatch | Write and review requirements; post questions or run the automatic gate |
| `factory-build.yml` | Dispatch | Develop, test, integrate, report, open or update the PR, review |
| `factory-merge-policy.yml` | `pull_request_target`, `pull_request_review`, dispatch | Set the `factory-policy` status |

- **Order.** Requirements and build share one workflow-level concurrency group, `factory`, with
  `queue: max` and no `cancel-in-progress`, so one issue runs at a time. Developer and tester are jobs in
  the same build run, so they still run in parallel. Commands stay outside the group so `/abort` works
  during a run.
- **Input.** Pass issue text, comments and inputs through `env`, never `${{ }}` inside `run`.
- **Labels.** Check the event sender's permission, not the issue author's. Ignore every label except
  `factory:low` and `factory:high`, and ignore those if a run already exists.
- **Edits.** Detect issue edits with GraphQL `Issue.lastEditedAt` and `editor` if available; otherwise
  compare title and body at the start and at the gate.
- **Permissions.** `contents: read` by default. Only the trusted jobs get an App token.
- **Caches.** Jobs that run agent-written code restore and save none. A cache saved by a run on `main`
  can be restored by other branches. Set `persist-credentials: false` on every checkout. (`ci.yml` keeps
  its Maven and npm caches on factory PRs: a PR's cache can't be read by `main`.)

### `factory-build.yml` jobs

| Job | Runs agent code? | Secrets |
|---|---|---|
| 1a. `develop`: agent container and test runner; upload changed tree | Only in the sidecar | Subscription token |
| 1b. `acceptance`: agent container and test runner; upload changed tree. Skipped if no criterion needs it | Only in the sidecar | Subscription token |
| 2. `apply`: check each role's paths, push `-dev` and `-test` branches | No | App token |
| 3. `integrate`: merge both; compile; run all tests on base and head; upload results | Yes | None |
| 4. `fix`: up to twice, if anything failed on head; developer with the failures, then `apply` and `integrate` again | Only in the sidecar | Subscription token |
| 5. `publish`: validate, write report, open or update PR | No | App token |
| 6. `review`: high risk; agent container, read-only checkout | No; guarded tools only | Subscription token |
| 7. `publish-review`: scan, record and post the review | No | App token |

- **Moving changes between jobs.** Mount the checkout without `.git`. An agent could plant hooks or Git
  config that a later trusted step would run. Each apply job makes a fresh checkout, copies the uploaded
  tree over it, deletes missing files, commits without hooks and runs Appendix A **from a separate
  checkout of `main`**. It never builds anything. `.factory/` documents are uploaded separately.
- **Merge conflicts.** The roles' paths don't overlap, so merging `-dev` and `-test` can't conflict.
- **Compile failure** on integration gets the fix rounds like any other failure. If it remains, the run
  goes to `needs-human`: both agents could compile through the runner.
- **Risk.** Every job takes the risk from `state.json`, not from an input or label, and passes it to
  Appendix A. Run the check for each role against only that role's commits.
- **Feedback rounds.** Also check the PR's whole change against `main` with the low-risk limits, so that
  several small rounds can't cross them.
- **Size and existing tests.** `check-paths.sh` prints the source size and every existing test file with
  removed lines. `publish` puts both in the PR description, using the PR's whole change against `main`.
- **Acceptance tests in CI.** `ci.yml` gains an `acceptance` job that starts the server with the driver
  and runs the merged acceptance tests, so they keep guarding `main` after merge. Until the driver
  exists, the job is skipped; a skipped job satisfies a required check.
- **Candidate branch.** A push to a factory branch runs no CI until a PR exists. Open the PR with the App
  token so that `ci.yml` runs.
- **Out-of-date branch.** If `main` moved since approval, build from the approved base SHA. The App has
  no Workflows permission, so it can't push a merge that includes a workflow change on `main`; the PR
  asks the user to click "Update branch" instead. A conflict goes to `needs-human`.

### Evidence

`integrate` records each test on base and on head. `publish` maps every `AC-n` to its tests by display
name, matching only names that start with this issue's `#<issue> AC-n:`, and checks:

| Coverage | Base | Head |
|---|---|---|
| `unit, fails-on-base` | Compiles and fails | Passes |
| `unit` | Not required | Passes |
| `driver`, `e2e` | Runs; for new behaviour it should fail on an assertion, or on an unknown card id the requirements name | Passes |
| `manual` | Not run | Build and lint pass; the user checks it |

Run base with the changed test files copied in. Where a unit test can't compile against base, leave its
whole file out of the base run rather than lose every other case's evidence. A failed assertion is the
expected base failure. So is the driver rejecting a card id that doesn't exist on base, when the
requirements add that card: a new card can't be placed on the board until it exists. Show any other
exception to the user. A criterion with no test, or a missing,
skipped or disabled test, is a failure.

Agent-written code runs in the same process as the tests, so it could fake results. The evidence guards
against mistakes, not malice; the user's code review is the final check. **The developer now tests its
own code,** so review `unit` tests without `fails-on-base` most closely. **`manual` criteria have no
automatic evidence at all.** Report them as unchecked, never as passed.

### Merge policy

GitHub doesn't let authors approve their own PRs, so raising the ruleset to one approval would lock the
user out of merging their own. Keep it at 0 and require a `factory-policy` commit status, with GitHub
Actions pinned as its expected source:

- **PR author is not a bot:** pass.
- **PR author is a bot, low risk:** pass only if `Richie-Moon`'s latest review is an approval of the
  **current head SHA**. Otherwise stay pending.
- **PR author is a bot, high risk:** as low, and `state.json` must show a review by the reviewing agent
  of the current head SHA.
- **Anything else from a bot,** including a missing or unreadable `state.json`: stay pending.

A new push or branch update needs all of these again. `publish-review` dispatches this workflow, so that
a review finishing after the approval updates the status. Read `state.json` from the state branch
through the API.

Use `GITHUB_TOKEN` with `statuses: write` and `pull-requests: read`. **Never check out PR code here:**
`pull_request_target` can run with write access. Read the PR fresh from the API, and treat any error as
not approved.

## 8. Containers, failures and limits

### Agent container

- Run Claude Code as a non-root user, with no Docker socket. Mount only the checkout, an output folder,
  and the factory's settings, hook and policy. Mount `.claude/`, `.github/` and `CLAUDE.md` read-only.
- Network access goes through a proxy that allows only the hosts Claude Code needs, plus `api.github.com`
  for high-risk requirements, plus the test runner on the private network. **The proxy doesn't add or
  read credentials.** Doing that with a subscription token is undocumented and may breach the terms on
  intermediating credentials.
- The agent's output is published, so blocking the network doesn't prevent a leak. The guard is the
  protection. Before posting, also refuse any output containing the token; an encoded copy would pass, so
  this is only a backstop.
- Give the token only to the step that runs Claude Code, as `CLAUDE_CODE_OAUTH_TOKEN`.

### Subscription

- The token comes from `claude setup-token`, run by the user in their own terminal and never in a Claude
  session. It lasts a year and is tied to their account. Deleting the secret **doesn't revoke it**, and
  the docs read so far don't say how to. Find out before creating it, and note its expiry date.
- Factory runs may use up the limits of the user's own sessions. Developer and tester run at the same
  time, and the requirements stage runs three sessions, so a run uses more than a single-agent design.
- **Turn usage credits off,** so reaching the limit can't cost money. The docs don't say what an
  unattended run does at the limit; treat any such failure as `needs-human`.
- Keep the factory personal. The terms restrict routing other people's requests through a subscription,
  so if anyone else is to drive it, switch to an API key.

### Failures

| Failure | Response |
|---|---|
| API or network error | One immediate retry, then `needs-human` |
| Invalid output | One retry with the validation error, then `needs-human` |
| Test runner error or timeout | One retry, then `needs-human` |
| Low-risk path or core file limit exceeded | Raise to high risk; discard the code |
| Tests still failing after the fix rounds | Open the PR as a draft |
| Timeout, turn cap, usage limit, expired token, conflict, path forbidden to both risks | `needs-human` |
| Lost runner or cancelled run | The label may be stuck; the user sends `/retry` or `/abort` |

- Report from a separate `always()` job that depends on the others and makes its own App token, because
  the failed step may have been token creation.
- `/retry` is allowed when the recorded run is no longer active, even if the stage isn't `needs-human`.
- Invoke scripts with `bash path`. The existing scripts are committed as non-executable.
- One status comment, edited in place, shows the stage, error, turns and run link.
- Retries reuse saved outputs and check for an existing comment, branch or PR before creating one.
- Starting caps: requirements 15 minutes and 20 turns; each requirements review 10 minutes and 17 turns;
  developer 30 minutes and 50 turns; tester 20 minutes and 33 turns; each fix round 20 minutes and 35
  turns; review 15 minutes and 20 turns. Time them in phase 1 and pilot A, and adjust; a cap that is
  hit costs a `/retry`, not quota. Don't rely on `--max-budget-usd`: whether it applies to a
  subscription isn't documented. After 3 build rounds on one issue (fix rounds not counted), stop at
  `needs-human`; `/retry` allows one more.

## 9. Build steps

### Phase 0: prepare

1. Create a GitHub App on this repo with Contents, Issues, Pull requests and Actions read/write, and
   Metadata read. **No Workflows permission.**
2. Create an Actions environment restricted to `main`. Add the variable `FACTORY_APP_CLIENT_ID` and the
   secret `FACTORY_APP_PRIVATE_KEY`. Turn usage credits off. **Don't create the subscription token yet;**
   nothing before step 6 needs it.
3. Delete the `CUSTOM_GITHUB_PAT` Actions secret; keep the local environment variable. Delete
   `factory-risk-label.yml` (anyone can set its risk by editing their issue), and change the form's risk
   options to High and Low, described as a suggestion. Set `FACTORY_AUTO_APPROVE` to `false`.
4. `CLAUDE.md` points to a controller-relative-gap memory note that exists only in local memory. Move that
   warning into `docs/UML/README.md`, so agents in CI see it.

### Phase 1: requirements skills

5. Write `write-requirements` and `review-requirements`. Run them locally on 3 to 5 saved issues,
   including one vague issue, one with instructions hidden in the text, and one with a planted
   contradiction the reviewers must find. Decide how the trusted card-data step gets the data: the jar
   that `convert-card` uses isn't in the checkout.

### Phase 2: requirements and approval

6. Add `.github/factory/tool-guard.mjs` (Appendix B) with its test cases, and build the agent container
   and proxy. **Checkpoint, with a dummy token:** in the real container, with the pinned version and
   `-p`:
   - the hook runs, and deleting or breaking it blocks every call
   - `cat /proc/self/environ`, `env` and `echo` are blocked, as are unlisted arguments and chains
   - Read, Grep and Glob can't reach `/proc` or anything else outside the checkout, including by symlink
   - a planted project hook, setting or `.mcp.json` doesn't run
   - Edit can't change the hook, policy, settings or scripts
   - only allowed hosts are reachable

   The dummy token can't reach the API, so drive these calls from a local stub that returns scripted
   tool calls through `ANTHROPIC_BASE_URL`. It also makes them repeatable for version upgrades. **Create
   the real token only after this passes,** then add it as `CLAUDE_CODE_OAUTH_TOKEN`.
7. Add `factory-commands.yml` and `factory-requirements.yml`. They must be on `main` to trigger.
8. **Checkpoint.** The factory can't write code yet, so attack it. Each of these must fail safely:
   - a stranger files the form, or comments `/approve`
   - an old or unknown version is approved (`/approve v1` after `v2` was posted, `/approve v9`), or
     `/approve` is sent without a version
   - `/approve v2` arrives after a risk raise has posted `v3`
   - `/approve` names a version that has open questions
   - the issue is edited after the snapshot
   - requirements contain a forged HTML comment marker
   - `/approve` appears in quoted text, an edited comment or a bot comment
   - a stage is dispatched by hand, or twice
   - with auto-approval on: an issue by a stranger, one edited mid-run, requirements with `engine/pool`
     or `server` in scope, a raised question, an open question, or `Risk: high`; each must stop the
     automatic approval
   - a label or issue edit tries to lower the risk

### Phase 3: merge policy

9. Add `factory-merge-policy.yml`, then make `factory-policy` a required check.
10. **Checkpoint,** for both risks: an unapproved App PR can't merge; an approved one can; a push after
    approval blocks it again; the user's own PR still merges. For high risk, approval with a missing or
    stale review by the reviewing agent can't merge. **Don't build phase 4 until this passes.**

### Phase 4: test runner and developer

11. Build the test runner image and `run-tests.sh`, and write `web-check.sh`. **Checkpoint:** code in the
    tree can't read any secret, reach the network, reach the proxy or the runner host, or leave anything
    behind for the next call; output is truncated and stripped; a mismatched dependency hash is refused.
12. Add Appendix A as `.github/factory/check-paths.sh`, and the starting `.github/factory/core-paths.txt`
    (section 2), with test cases for both roles and risks.
13. Write `implement-changes` and `review-changes`. Test them by hand with saved inputs.
14. Add `factory-build.yml` without the tester jobs.
15. **Checkpoint:** one deliberate bug that a `fails-on-base` test must catch, one such test that passes
    on base, one out-of-path edit, one symlink, one planted Git hook, one large low-risk change (it must
    be flagged, not stopped), one small low-risk edit to a core engine file, one weakened existing test
    (it must be listed in the PR), one unit test failure the fix rounds must fix, one failure they can't
    fix (they must stop after two), one `/revise` on the PR that changes a criterion, and one web change
    that breaks the build. Plant a logic error for the reviewing agent to find.

### Phase 5: driver and tester

16. **The user builds the game driver** (section 6), with its own tests and documentation.
17. Add `run-acceptance.sh`, write `write-acceptance-tests`, enable the tester jobs, and enable the
    `acceptance` job in `ci.yml`.
18. **Checkpoint:** a criterion the tester can't express through the driver is reported, not
    reinterpreted; an acceptance test that fails for a setup error on base is flagged, except an unknown
    id for the card being added; the developer can't edit an acceptance test; the fix rounds see the
    failures; an old issue's `AC-3` test isn't counted for this issue's `AC-3`.

Phases 1 to 4 can be pilot-tested before the driver exists; the tester stage is then skipped.

### Phase 6: pilot

19. **Pilot A, low risk with auto-approval off:** engine bug fixes first, starting with issue #2 once it
    has constraints and acceptance criteria, then small web changes. Judge the two kinds separately.
    Record what the automatic gate would have decided, each PR's source size and core files touched,
    and whether the user would have approved its requirements unseen. Set the core file list and the
    **Large change** threshold from this.
20. **Pilot B, high risk:** a small `server/` change or engine feature.
21. **Turn auto-approval on** after about 10 low-risk issues including at least 3 for `web/`, if the user
    would have approved every set of requirements the gate passed. Turn it off again after any defect a
    requirements review would have caught.
22. Record, per issue: rounds, turns, effect on subscription limits, time to PR, questions raised,
    requirements revisions (including amendments from PR `/revise`), escalations, fix rounds used,
    first-integration failures and their cause (code, test or requirement), and defects found after
    merge.

Before phase 2, consider running phases 1 and 4 locally with the same skills and `check-paths.sh`, to
see whether the split produces mergeable PRs before building the CI machinery.

## 10. Open questions

1. Test runner: sidecar (section 5), API key, or a local factory? The sidecar is the design above.
2. Where do acceptance tests live, and in what language? A Java module using the driver, or the
   TypeScript project Playwright will use? Appendix A assumes `acceptance/src/`.
3. Does low risk need both requirements reviewers, or only the tester's?
4. Should `review-changes` also run at low risk, now that the developer tests its own code?
5. Which models write, review, implement and test?
6. How is a `setup-token` token revoked? Needed before step 6 ends.
7. Is the core engine file list right, and is 8 source files or 150 changed lines a useful **Large
   change** threshold? Set both from pilot A's data.
8. Should the global `factory` concurrency group stay, given that a run may take two hours? It keeps
   subscription use predictable, at the cost of a queue.

**Verify while building** (assumed, or not settled by the documentation read so far):

- Whether GraphQL `Issue.lastEditedAt` and `editor` report body edits.
- Whether the ruleset's code-owner review blocks an App PR with 0 required approvals. The merge policy
  must work either way.
- `queue: max` is documented at workflow level; run it once to confirm the behaviour.
- `pull_request_review` and `pull_request_target` can both set the status on the PR head, and a required
  status isn't satisfied by a stale one.
- Hooks from `--settings` run in `-p` mode, and how to load no other setting sources.
- `"onFailure": "block"` is supported by the pinned version. The documentation gave v2.1.295 or later.
- Whether `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` covers `CLAUDE_CODE_OAUTH_TOKEN`.
- Which hosts Claude Code needs with a subscription token.
- That GitHub-hosted runners allow a private Docker network with no internet access for the sidecar.
- Whether Anthropic's `claude-code-action` covers the runner, token handling and posting, which would
  replace part of sections 7 and 8.

## 11. Deferred

Add one when pilot results justify it.

| Deferred | Add when | Note |
|---|---|---|
| Automatic review loop | Reports prove reliable | A human after 6 interactions, not counting the initial report. Findings have an id, criterion, severity and evidence; the developer answers `fixed` or `disputed` with evidence; fundamental disagreement goes to the user |
| Reviewing agent for low risk | Defects get through low-risk merges | Reuse `review-changes` |
| More automatic fix rounds | Two rounds often aren't enough | Cap rounds; each needs new evidence |
| Medium tier | High risk proves too heavy for much of its work | One requirements gate, merge gate |
| Playwright (`e2e`) | The user has set it up by hand | Then allow `e2e` coverage and replace `manual` criteria |
| Sweeper, quota pause, reminders | Stuck runs are a real nuisance | Scheduled workflows can be late; check GitHub's inactivity rules |
| Other 10 `factory:*` labels, including `factory:medium` | Their feature is added | Harmless until then |

## 12. Known risks

1. **Self-confirming unit tests.** The developer tests its own code. Mitigations: `fails-on-base`
   evidence for bug fixes, every `unit` criterion mapped to a named test, `driver` coverage preferred,
   and the user's review. Fix rounds make it worse, since the developer may change a failing test
   instead of the code; existing tests with removed lines are listed in the PR for that reason.
2. **The driver is a single point of trust.** Every acceptance test passes through it.
3. **A vague observable contract** makes acceptance tests fail for reasons unrelated to the feature. The
   requirements reviewers must reject it.
4. **The sidecar runs untrusted code by design.** It must have no secrets, no network, no shared cache
   and a time limit, and its image must come from `main`.
5. **Until the driver exists, there is no independent test author,** and the factory relies on the
   developer's tests and the user's review. Pilot on bug fixes with `fails-on-base` evidence until then.
6. **Requirements amended at the PR** skip the requirements reviewers. A `/revise` that is ambiguous
   can produce criteria that developer and tester read differently; the user's merge review must catch
   it.
7. **Scope.** The design builds a GitHub App, 4 workflows, an agent container, an egress proxy, a test
   runner, a guard hook and a stub API, for one reviewer who already reviews every merge. Most of it
   guards the subscription token because agents run in public CI. A local factory (section 5,
   alternatives) avoids most of it.

## Appendix A. `.github/factory/check-paths.sh`

Adapted for the developer and tester roles from a version tested locally on 2026-11-29 with 121 cases.
**This version is untested.** It allows only listed paths. Resources are excluded, since they can
configure the test runner or the server. The acceptance test folder is provisional (open question 2).
Anything under `docs/` is allowed at both risks, but binary files there, such as the rendered UML
`.png` diagrams, are still rejected because their lines can't be counted. An agent that changes a
`.puml` file leaves its `.png` stale; the user re-renders it.

```bash
#!/usr/bin/env bash
# Usage: check-paths.sh developer|tester low|high <base-sha> <head-sha>
# Stdout, for the PR description: "size <source files> <changed source lines>", and
# "existing-test <path> <removed lines>" for every existing test with removed lines (deleted included).
# Problems go to stderr. Exit: 0 ok; 1 a check failed; 2 bad usage.
set -euo pipefail
(( $# == 4 )) || { echo "Usage: check-paths.sh developer|tester low|high <base> <head>" >&2; exit 2; }
role=$1 risk=$2 base=$3 head=$4
core=$(dirname "$0")/core-paths.txt   # from the main checkout, like this script
[[ -r $core ]] || { echo "Missing $core" >&2; exit 2; }
case $role-$risk in
  developer-low) allowed='^(engine/src/(main|test)/java/.+\.java|docs/.+|web/src/.+\.(ts|tsx|css|svg))$' ;;
  developer-high) allowed='^((engine|server)/src/(main|test)/java/.+\.java|docs/.+|web/src/.+\.(ts|tsx|css|svg)|web/index\.html|web/public/[^/]+\.svg)$' ;;
  tester-low|tester-high) allowed='^acceptance/src/.+\.(java|ts)$' ;;
  *) echo "Unknown role or risk: $role $risk" >&2; exit 2 ;;
esac
raw=$(mktemp); trap 'rm -f "$raw"' EXIT
git diff --raw -z --no-renames --no-abbrev "$base" "$head" -- > "$raw"
if [[ ! -s $raw ]]; then
  [[ $role == tester ]] && exit 0   # no criterion needed an acceptance test
  echo "No changes" >&2; exit 1
fi
bad=0 files=0 lines=0
reject() { printf '%s: %q\n' "$1" "$2" >&2; bad=1; }
is_test() { [[ $1 =~ ^(engine|server)/src/test/ || $1 == acceptance/* ]]; }
while IFS= read -r -d '' meta && IFS= read -r -d '' file; do
  read -r _ mode _ _ status <<< "$meta"
  case $mode in 100644|100755|000000) ;; *) reject "Not a regular file" "$file"; continue ;; esac
  [[ $file =~ $allowed && ${file##*/} != CLAUDE.md ]] || { reject "Outside $role $risk paths" "$file"; continue; }
  if [[ $risk == low ]]; then
    if [[ $file == */pool/* ]]; then reject "Card data needs high risk" "$file"; continue; fi
    if [[ $file == web/src/protocol.ts ]]; then reject "Server protocol needs high risk" "$file"; continue; fi
    if grep -qxF -- "$file" "$core"; then reject "Core engine file needs high risk" "$file"; continue; fi
  fi
  stat=$(git diff --numstat --no-renames --text --no-textconv --diff-algorithm=myers "$base" "$head" -- ":(literal)$file")
  read -r added removed _ <<< "$stat"
  # Binary files give "-". Reject them: a bash arithmetic error would skip the rest and exit 0.
  [[ $added =~ ^[0-9]+$ && $removed =~ ^[0-9]+$ ]] || { reject "Can't count lines" "$file"; continue; }
  if is_test "$file"; then
    # Changing or deleting an existing test is allowed at both risks, but always reported.
    if [[ $status != A ]] && (( removed > 0 )); then
      printf 'existing-test %q %d\n' "$file" "$removed"
    fi
    continue   # tests don't count towards the size
  fi
  files=$((files + 1)) lines=$((lines + added + removed))
done < "$raw"
printf 'size %d %d\n' "$files" "$lines"
(( bad == 0 )) || exit 1
exit 0
```

Test cases to write, at least: allowed and forbidden paths per role and risk; nested `CLAUDE.md`; build
files; a production file in a folder called `test`; a developer adding, extending and weakening an
existing test (reported, not rejected); a tester changing an existing acceptance test (reported);
deleting a source file (allowed, counted) and an existing test file (reported); a test renamed into
source; a symlink; binary content; size counting source only, at both risks; a small edit to a core file
at each risk; a missing `core-paths.txt`; card data; odd file names; web source and config; an empty
diff for each role; a bad SHA; the wrong number of arguments; and an unknown role or risk.

## Appendix B. `.github/factory/tool-guard.mjs`

Tested locally on 2026-11-29 with Node 24 on Windows, 77 cases: exact, altered, chained and redirected
commands, extra Bash options, outside paths, symlinked and dangling paths, globs, unlisted skills and
tools, malformed input and a missing policy. **Not tested inside Claude Code or on Linux;** that is the
step 6 checkpoint. It leaves `Edit(path)` rules and Appendix A to limit which files a role may change.

```js
// PreToolUse hook: allow listed tool calls, block everything else (exit 2).
// Usage: node tool-guard.mjs <policy.json>
// policy: {"root": "/work", "commands": ["exact command"], "skills": ["implement-changes"]}
import fs from 'node:fs';
import path from 'node:path';

const block = (why) => { process.stderr.write(`Blocked by factory: ${why}\n`); process.exit(2); };

// Resolve symlinks in the part of the path that exists, then append the rest.
function real(p) {
  try { return fs.realpathSync(p); } catch (e) {
    if (e.code !== 'ENOENT') throw e;
    // A dangling symlink exists as a link: refuse it rather than guess its target.
    if (fs.lstatSync(p, { throwIfNoEntry: false })) throw new Error('dangling link');
    const up = path.dirname(p);
    if (up === p) throw e;
    return path.join(real(up), path.basename(p));
  }
}

try {
  const policy = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const { tool_name: tool, tool_input: input } = JSON.parse(fs.readFileSync(0, 'utf8'));
  const root = fs.realpathSync(policy.root);
  const inside = (p) => {
    if (typeof p !== 'string' || p === '' || /[\0~]/.test(p)) block('bad path');
    const r = real(path.resolve(root, p));
    if (r !== root && !r.startsWith(root + path.sep)) block('path outside the checkout');
  };
  const relativeGlob = (g) => {
    if (typeof g !== 'string' || /^[/\\~]|^[A-Za-z]:|\.\.|\0/.test(g)) block('glob must stay in the checkout');
  };

  switch (tool) {
    case 'Bash': {
      const extra = Object.keys(input).filter((k) => !['command', 'description', 'timeout'].includes(k));
      if (extra.length) block(`Bash option not allowed: ${extra.join(', ')}`);
      if (!policy.commands.includes(input.command)) block('command not on the allowlist');
      break;
    }
    case 'Skill':
      if (!policy.skills.includes(input.skill)) block('skill not on the allowlist');
      break;
    case 'Read': case 'Edit': case 'Write':
      inside(input.file_path);
      break;
    case 'Grep': case 'Glob':
      if (input.path !== undefined) inside(input.path);
      if (tool === 'Glob') relativeGlob(input.pattern);
      if (input.glob !== undefined) relativeGlob(input.glob);
      break;
    default:
      block(`tool not allowed: ${tool}`);
  }
} catch (e) {
  block(`guard error: ${e.message}`); // any failure must block
}
```

Settings entry:

```json
{
  "permissions": { "blockReadsOutsideWorkingDirectories": true },
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "node /factory/tool-guard.mjs /factory/policy.json",
            "onFailure": "block"
          }
        ]
      }
    ]
  }
}
```

## References

- Claude Code: [CLI](https://code.claude.com/docs/en/cli-reference), [permissions](https://code.claude.com/docs/en/permissions), [headless](https://code.claude.com/docs/en/headless), [skills](https://code.claude.com/docs/en/skills), [hooks](https://code.claude.com/docs/en/hooks), [authentication](https://code.claude.com/docs/en/authentication), [legal and compliance](https://code.claude.com/docs/en/legal-and-compliance)
- GitHub: [concurrency](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency), [workflow events](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows), [ruleset rules](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets), [GITHUB_TOKEN](https://docs.github.com/en/actions/concepts/security/github_token)
