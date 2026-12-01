# Software factory: handoff

Last updated: 2026-11-29

This file is self-contained: you don't need the conversations it came from. It replaces an earlier,
larger design; section 10 lists what was deferred.

## 1. Current status

**Goal:** add an AI "software factory" to `Richie-Moon/TCGPocketBattler`. A labelled issue is planned,
implemented and tested or checked by AI. A human approves every merge, and for high risk also the plan and test plan, in one approval.

**Next:** section 8, phase 0.

| Already in the repo | Note |
|---|---|
| Java 25 / Maven / JUnit 5 in `engine/` and `server/` | `web/` has no test runner |
| `.github/workflows/ci.yml` | `build`, `test`, `lint` on every PR |
| `main` ruleset, no bypass | PR, code-owner review, 0 approvals, the 3 CI checks, branch up to date, stale reviews dismissed |
| `.github/CODEOWNERS` | `* @Richie-Moon` |
| `.github/ISSUE_TEMPLATE/factory-work.yml` | Applies `factory`; has a High/Medium/Low dropdown. Change in phase 0 |
| `.github/workflows/factory-risk-label.yml` | Copies the dropdown to a risk label. Delete in phase 0 |
| `factory` and 17 `factory:*` labels | 5 state labels and 2 risk labels are used |
| `view-issue` and `comment-issue` skills and scripts | Usable by the factory; see section 5 |
| `CUSTOM_GITHUB_PAT` Actions secret | Remove from Actions (phase 0) |

Not built: the GitHub App, the subscription token, every workflow in section 6 and every skill in
section 5. Only the scripts in Appendices A and B have been tested, and only locally.

### Decisions made by the user

| Decision | Source |
|---|---|
| Issue, plan, human approval, implement, test, human merge | Original design |
| Separate implementing and testing AIs; the implementer writes no tests | Original design |
| Test claims are backed by evidence | Original design |
| Planning, implementing and testing are skills | Original design |
| No automatic review loop for now | 2026-11-29 |
| Two flows: low risk with auto-approval and fewer gates, high risk with more gates | 2026-11-29; replaces one tier |
| Both flows may change `web/` | 2026-11-29 |
| Reviewing and merging the PR is the whole merge gate; no separate confirmation command | 2026-11-29 |
| Write test **cases** in the plan, but test **code** after implementation | 2026-11-29 |
| The user is the only human reviewer | 2026-11-29 |
| High risk has 2 human gates: plan and test plan together, then merge | 2026-11-29; replaces 3 gates |
| High risk gets a separate, general reviewing agent instead of a security reviewer | 2026-11-29 |
| Use the user's Claude subscription instead of an API key | 2026-11-29 |
| Agents may use Bash, but only to run specific allowed commands, such as scripts in `.claude/scripts` | 2026-11-29 |

Everything else here is proposed detail.

## 2. The workflow

| | Low | High |
|---|---|---|
| For | Small engine and web changes | Everything else the factory may do |
| Test cases | In the plan, by the planner | In a test plan, by a separate agent |
| Plan gate | Auto-approved if it passes the checks below | `/approve <sha>` covers plan and test plan |
| Reviewing agent | No | Yes, advisory |
| Merge gate | Approving review | Approving review, with the rollback plan and the agent's findings |
| Human gates | **1** | **2** |

No flow ever merges by itself. Neither flow handles infrastructure, dependencies, build files,
resources or migrations; Appendix A rejects those paths. In `web/` that means `package.json`, the
lockfile, and the Vite, TypeScript and oxlint config, because they run or control code in the build. Authentication, ratings and database
**Java code** is high risk.

### Starting a run

1. File an issue with a goal, constraints and acceptance criteria. The form's `factory` label and risk
   field are only a request and a suggestion.
2. The user applies `factory:low` or `factory:high`. This starts the run, and only counts from someone
   with write access. If both labels are present, use high.
3. The risk is recorded in `state.json` and fixed. **It can only go up.** Editing labels or the issue
   has no further effect. To lower it, `/abort` and start again.

### Low risk

1. **Plan.** The workflow snapshots the issue and runs `/plan-changes`, which returns a plan with test
   cases, or questions.
2. **Automatic plan gate.** The workflow, not the AI, approves the plan if every check passes:
   - the repository variable `FACTORY_AUTO_APPROVE` is `true`
   - the user wrote the issue, and no one has edited it since the run started
   - the planner said `Risk: low`
   - every file listed is allowed for low risk, and there are at most 5 source files
   - every test case is `fails-on-base`, `passes-on-base` or, for `web/` only, `manual`
   - if it changes engine code, at least one case is `fails-on-base`; if it changes `web/`, at least one
     is `manual`
   - there are no open questions

   It posts the plan with the result and continues at once. `/abort` stops it. If only the variable is
   off, the plan waits for `/approve <sha>` and stays low risk. **Any other failed check needs a human to step in and diagnose the situation, .**
3. **Implement, test and report.** As below.
4. **Recheck.** Appendix A applies the low-risk limits to the actual change: engine Java, `docs/UML` and
   `web/src` (except `protocol.ts`) only, at most 5 files and 150 changed lines, no deleted files, and only additions to
   existing tests. A violation, or a significant deviation, discards the code and raises the run to
   high risk.
5. **Merge gate.** The user reviews the code and, for the first time, the plan and test cases, and does
   any manual checks.

### High risk

1. **Plan.** As low risk, plus risks, rollback and data impact, but without test cases. Questions go to
   the user before any test plan is written.
2. **Test plan.** `/plan-testing` runs next, in a fresh session. It works from the issue and the plan,
   with the issue's acceptance criteria as the authority, and includes abuse and failure cases. It must
   report anything the plan misses or contradicts.
3. **Plan gate.** Both documents are posted together. One `/approve <sha>` covers both.
   `/revise <feedback>` reruns the planner and then the test planner, so the tests never describe an
   outdated plan. **Nothing is implemented before this approval.**
4. **Implement, test and report.** As below.
5. **Review.** `/review-changes` runs in a fresh session without edit access to code. It checks the
   change against the issue and both plans, and reports findings on the PR: correctness, missed
   criteria, weak or missing tests, project rules and security. It never approves anything.
6. **Merge gate.** The user reviews the code, tests, rollback plan and findings, does any manual checks,
   approves the PR and merges it. Approving the PR accepts any open findings.

### Implement, test and report (both)

- `/implement-changes` writes source code and a summary, including any deviations from the plan. A job
  without secrets checks that it compiles.
- `/write-tests`, in a separate session, codes the approved cases. It may read the implementation to
  make the tests compile, and may add cases, but may not drop or weaken an approved one. If a case
  can't be coded as approved, it says so.
- **For `web/`,** which has no test runner, a job without secrets runs `npm ci`, `npm run build` and
  `npm run lint`. The PR lists each `manual` case as an unticked checkbox with exact steps and the
  expected result, usually using `?demo`. If no case can be coded, the workflow skips `/write-tests`.
- A job without secrets runs all the tests. The workflow opens a PR whose description has the risk,
  who approved the plan (the user or the automatic gate), the change summary, deviations, a result per
  criterion and a CI link. A failing test still opens the PR, as a draft.
- At the merge gate, `/revise <feedback>` on the PR starts another implement and test round. If the
  plan itself is wrong, `/revise` on the issue returns to planning and closes the PR.

### Raising the risk

Automatic checks or `/escalate` move a low-risk run to high. The workflow records it, replaces the risk
label, closes any PR, discards the code and plans again as high risk. Nothing approved at low risk
carries over.

### Labels

Labels are for display only. `state.json` (section 4) is the authority.

| Label | Meaning |
|---|---|
| `factory` | Request from the issue form; starts nothing |
| `factory:low`, `factory:high` | Start signal, then the current risk |
| `factory:planning` | Plan being written |
| `factory:awaiting-plan-approval` | Plan (and test plan) or questions posted |
| `factory:implementing` | Code and tests being written |
| `factory:awaiting-review` | PR ready for the user |
| `factory:needs-human` | Failed or stopped; the status comment says why |

### Commands

Accepted only from people with write access, on newly created comments, in a stage where they make
sense. The command must be the first line of the comment.

| Command | Where | Effect |
|---|---|---|
| `/approve <sha>` | Issue | Approve exactly that plan and, for high risk, its test plan; rejected unless it is the latest |
| `/escalate` | Either | Raise a low-risk run to high |
| `/revise <feedback>` | Issue | Revise the plan (and test plan), or answer questions |
| `/revise <feedback>` | PR | Another implement and test round |
| `/retry` | Either | Re-run the failed stage; on a PR awaiting review, re-run its tests and review |
| `/abort` | Either | Cancel the active run and close the PR; keep the branch |

## 3. Rules

1. **Workflows control, skills reason.** Workflows own state, permissions, limits and all GitHub writes.
2. **The repo is public.** Anything posted is published, and anyone can write an issue or comment.
3. **No write-capable GitHub token for agents, and no PAT in Actions.** A PAT comment appears to come
   from its owner, so an agent holding one could post a valid-looking `/approve`. A local session with
   the PAT or `gh` could still post as the user, so local sessions must not post factory commands
   unless told to.
4. **Agents can't reach the subscription token.** Claude Code must hold it, so agents run only allowed
   tools and commands (section 5), and nothing they write is executed while it is present.
5. **Never take state from comments.** The App posts agent-written text, so even its own comments can
   contain forged markers. Strip HTML comments from agent text before posting it.
6. **Approval pins everything the next stage reads,** whether the user or the automatic gate gives it.
   After approval, skills use the snapshot, never the live issue. Feedback reaches an agent only from authorised commands.
7. **Issue text, feedback and agent output are untrusted data.**
8. **Separate roles and contexts.** The implementer can't change tests and the tester can't change
   source. Appendix A enforces this by path.
9. **Recheck on start.** Every stage compares `state.json` with its inputs before acting, so a stale or
   manual dispatch exits without changing anything.
10. **Factory code comes from `main`,** never from a branch an agent wrote. This covers skills, scripts
    and prompts.
11. **An AI never lowers risk or approves.** It may raise risk. Automatic approval is a fixed set of
    checks in a workflow, on data the workflow verified.
12. **No AI attribution.** Commits follow Conventional Commits, are made by the workflow, and contain no
    mention of Claude Code, as `CLAUDE.md` requires. Check the PR title and body too.

## 4. State

Branch `factory/state/<issue>`, written only by workflows using the App. Commits are appended, never
force-pushed, so an approved SHA stays reachable.

| File | Written by | Content |
|---|---|---|
| `issue.json` | Workflow | Title, body, author and URL; no comments |
| `feedback.md` | Workflow | Authorised `/revise` text, oldest first |
| `plan.md` or `questions.md` | Planner | See section 5 |
| `test-plan.md` | Test planner | High risk only |
| `implementation.md`, `test-report.md`, `review.md` | Implementer, tester, reviewer | Summaries; the review names the SHA it read |
| `state.json` | Workflow | Stage, risk and why it changed, base SHA, plan SHA, approved SHA, approver (user or `auto`), approval comment id, reviewed SHA, run id, PR number, rounds, turns |

The plan SHA is the state-branch commit containing the plan, the test plan if any, the snapshot and the base SHA. The next
commit records the plan SHA in `state.json`. `/approve` takes the full SHA. Code goes on
`factory/issue-<issue>`. State never merges into `main`.

## 5. Skills

In `.claude/skills/<name>/SKILL.md`. Each reads files from `.factory/<issue>/`, writes its document
there and treats its inputs as data.

| Skill | Reads | Writes | Allowed commands |
|---|---|---|---|
| `plan-changes` | Snapshot, feedback, code | `plan.md` or `questions.md` | High: `view-issue.sh`. Low: none |
| `plan-testing` (high) | Snapshot, current plan, feedback, code | `test-plan.md` | None |
| `implement-changes` | Snapshot, approved plans, feedback, code | Source, `implementation.md` | `compile-check.sh`, `web-check.sh` |
| `write-tests` | Snapshot, approved plans, feedback, code | Tests, `test-report.md` | `compile-check.sh` |
| `review-changes` (high) | Snapshot, approved plans, diff, test results, code | `review.md` | None |

All have Read, Grep, Glob, Edit, Write and Skill, set with `--tools`, plus Bash if they have an allowed
command. Pre-approve them with
`--allowedTools`, scoping writes with `Edit(path)`, which covers every file-editing tool. Use
`--permission-mode dontAsk`, `--strict-mcp-config` and a turn cap. Pin an exact Claude Code version.

### Allowed commands

**`--allowedTools` can't enforce this.** Claude Code runs a built-in set of commands, including `cat`,
`ls` and `grep`, without approval in every mode, and that set can't be turned off. The limit comes from
the **`tool-guard.mjs` hook (Appendix B)**, which blocks every call that isn't listed:

- **Bash:** the whole command must equal an entry in the stage's policy file. No wildcards, chains,
  redirects, extra spaces or background runs. The workflow writes the policy with the issue number
  filled in.
- **Files:** every path must resolve inside the checkout, including through symlinks.
- **Skills:** only those listed for the stage.
- **Anything else,** and any error in the hook, is blocked.

| Exact command | Stage | Why it is safe |
|---|---|---|
| `bash .claude/scripts/view-issue.sh <issue>` | High-risk plan | Read-only, one issue number. `CUSTOM_GITHUB_PAT` is set to the job's `GITHUB_TOKEN` with `issues: read`, never to a PAT |
| `bash .claude/scripts/compile-check.sh` | Implement, test | No arguments. Runs `javac -proc:none`, which compiles the agent's code without running it |
| `bash .claude/scripts/web-check.sh` | Implement | No arguments. Runs `tsc` and `oxlint`, which read the agent's code without running it; not Vite |

To add a command, check that it:

1. is a script from `main`, mounted read-only;
2. takes fixed arguments;
3. **never runs code or config the agent can edit.** This rules out `mvn`, `npm`, `java` and test
   runners, because that code could read the token. The secret-free jobs run those;
4. can't write to GitHub, reach new hosts or print its environment.

**`comment-issue.sh` is not on any agent's list.** An agent calling it would publish text before it has
been scanned for secrets and stripped of markers. Trusted workflow steps may use it, with
`CUSTOM_GITHUB_PAT` set to the App token; it handles issues but not PRs.

`view-issue.sh` also returns comments, and so strangers' text. That is acceptable only where a human
approves the plan, so **low-risk planning doesn't get it**. Treat it as background: the snapshot is the
requirement. For either risk, if the live title or body differs from the snapshot when planning ends, plan again.

`compile-check.sh` (not written yet) compiles `engine/` and `server/`, main and test, to a temporary
folder. Use a classpath from the image and set no processor path, run under `env -i`, accept only file
names matching `[A-Za-z0-9_/.-]+`, and limit the output length.

`web-check.sh` (not written yet) copies only `web/src` to a temporary folder and adds `package.json` and
the TypeScript and oxlint config from `main`. Use `node_modules` from the image, read-only, and call its
binaries directly, never through `npm` or `npx`. Run under `env -i` and limit the output length.

### Session configuration

- Pass hooks and settings with `--settings` from a `main` checkout mounted read-only outside the agent's
  checkout. Load no user, project or local settings and no MCP servers. Project hooks and settings run
  as processes that could inherit the token.
- Set the hook's matcher to `*` and `"onFailure": "block"`. Otherwise a hook that crashes or times out
  lets the call through.
- Also set `permissions.blockReadsOutsideWorkingDirectories`, and `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1`
  if it proves to cover the OAuth token. These back up the hook; they don't replace it.
- Set no `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN`: both override the subscription token. Don't use
  `--bare`: it ignores that token and `CLAUDE.md`. It is due to become the default for `-p`, so recheck
  authentication before changing the pinned version.

### Plan format

The workflow rejects a plan without these headings. Low-risk checks read them, so their format is strict:

- `## Summary`: its first line is `Risk: low` or `Risk: high`.
- `## Acceptance criteria`: numbered `AC-1`, `AC-2`..., in Given/When/Then form.
- `## Proposed changes`: one full path per line as `` - `path` `` followed by the reason.
- `## Test cases` (low: in `plan.md`; high: in `test-plan.md`): numbered `T-1`..., each naming its criterion, setup, action, exact expected result
  and base behaviour:
  - `fails-on-base`: a bug fix; the test compiles against the old code and fails there.
  - `passes-on-base`: existing behaviour to preserve.
  - `new-api`: can't compile against the old code.
  - `manual`: `web/` only. Exact steps and the expected result, for the user to check by hand. Behaviour
    the engine or server tests can cover must not be `manual`.
- `## Existing tests to change` (same file as the test cases): one full path per line as `` - `path` ``, or `None`. This includes
  adding to an existing file such as `IEffectTest`, and names any behaviour whose expected result
  changes. Only the tester edits these.
- `## Risks`, and for high risk also `## Rollback` and `## Data impact`
- `## Open questions`: `None`, or the questions.
- `## Out of scope`

A test plan has `## Test cases`, `## Existing tests to change` and `## Problems with the plan` (`None`, or
a list shown first in the posted comment).

For card work, the plan quotes the source data for HP, costs, retreat, weakness and ids, because the
shape tests don't check them. **Adding a card or changing its numbers is high risk:** the user compares
them with the printed card at the plan gate. The low-risk check rejects any file under `pool/`.

### Deviations

`implementation.md` lists every departure from the plan. These don't open a PR. They raise a low-risk run
to high, and stop a high-risk run at `factory:needs-human`: changed acceptance criteria, changed public behaviour outside the plan, an approved
test case that can't be coded, or a file outside the allowed paths. Anything smaller goes in the PR
description for the user to judge.

## 6. Workflows

| File | Trigger | Job |
|---|---|---|
| `factory-commands.yml` | `issues: labeled`, `issue_comment: created` | Check actor, stage and risk, record, dispatch |
| `factory-plan.yml` | Dispatch | Plan, ask questions or plan tests; run the automatic gate |
| `factory-build.yml` | Dispatch | Implement, test, report, open or update the PR |
| `factory-merge-policy.yml` | `pull_request_target`, `pull_request_review`, dispatch | Set the `factory-policy` status |

- **Order.** Plan and build share one workflow-level concurrency group, `factory`, with `queue: max` and
  no `cancel-in-progress`. One agent run at a time is enough. Commands stay outside the group so
  `/abort` works during a run.
- **Input.** Pass issue text, comments and inputs through `env`, never `${{ }}` inside `run`.
- **Labels.** Check the event sender's permission, not the issue author's. Ignore every label
  except `factory:low` and `factory:high`, and ignore those if a run already exists.
- **Permissions.** `contents: read` by default. Only the trusted jobs get an App token.
- **Caches.** Jobs that run agent-written code restore and save none. A cache saved by a run on `main`
  can be restored by other branches. Set `persist-credentials: false` on every checkout.

### `factory-build.yml` jobs

| Job | Runs agent code? | Secrets |
|---|---|---|
| 1. `implement`: container run; upload changed tree | No; guarded commands only | Subscription token |
| 2. `apply-source`: check paths, push candidate branch | No | App token |
| 3. `compile`: build the candidate; for `web/`, also `npm ci`, build and lint | Yes | None |
| 4. `test-write`: container run, fresh session; upload changed tree | No; guarded commands only | Subscription token |
| 5. `apply-tests`: check paths, push candidate branch | No | App token |
| 6. `run`: tests on base and on head; upload Surefire XML | Yes | None |
| 7. `publish`: validate, write report, open or update PR | No | App token |
| 8. `review`: high risk; container run, read-only checkout | No; guarded tools only | Subscription token |
| 9. `publish-review`: scan, record and post the review | No | App token |

- **Moving changes between jobs.** Mount the checkout without `.git`. An agent could plant hooks or Git
  config that a later trusted step would run. Each apply job makes a fresh checkout, copies the uploaded
  tree over it, deletes missing files, commits without hooks and runs Appendix A **from a separate
  checkout of `main`**. It never builds anything. `.factory/` documents are uploaded separately.
- **Compile or test failure.** The agent should have fixed compile errors with `compile-check.sh`, so if
  `compile` fails, stop at `needs-human`. If only tests fail, publish a draft PR with the failures. The
  implementer can't run tests, so it learns of failures only through `/revise` on the PR.
- **Risk.** Every job takes the risk from `state.json`, not from an input or label, and passes it to
  Appendix A. Run the check for each role against only that role's commit.
- **Feedback rounds.** Also check the PR's whole change against `main` with the low-risk limits, so that
  several small rounds can't exceed them. Sum the implementer's commits; the limits don't apply to tests.
- **Candidate branch.** A push to `factory/issue-<issue>` runs no CI until a PR exists. Open the PR with
  the App token so that `ci.yml` runs.

### Evidence

`run` records each test on base and on head. `publish` maps `T-n` to its test method and checks:

| Case | Base | Head |
|---|---|---|
| `fails-on-base` | Compiles and fails | Passes |
| `passes-on-base` | Passes | Passes |
| `new-api` | Not run | Passes |
| `manual` | Not run | Build and lint pass; the user checks it |

Run base with the changed test files copied in. If `new-api` cases stop that compiling, put them in
separate test files so the other cases can still run. A failed assertion is the expected base failure;
show any other exception to the user. A missing, skipped or disabled case is a failure.

Agent-written code runs in the same process as the tests, so it could fake results. The evidence guards
against mistakes, not malice; the user's code review is the final check. `new-api` cases have no base
failure to prove them, so review those tests most closely. **`manual` cases have no automatic evidence
at all:** build and lint show only that the code compiles. Report them as unchecked, never as passed.

### Merge policy

GitHub doesn't let authors approve their own PRs, so raising the ruleset to one approval would lock
the user out of merging their own. Keep it at 0 and require a `factory-policy` commit status instead:

- **PR author is not a bot:** pass.
- **PR author is a bot, low risk:** pass only if `Richie-Moon`'s latest review is an approval of the
  **current head SHA**. Otherwise stay pending.
- **PR author is a bot, high risk:** as low, and `state.json` must show a review by the reviewing agent of the current
  head SHA.
- **Anything else from a bot,** including a missing or unreadable `state.json`: stay pending.

A new push or branch update needs all of these again. `publish-review` dispatches this workflow, so
that a review finishing after the approval updates the status. Read `state.json` from the state branch through the API.

Use `GITHUB_TOKEN` with `statuses: write` and `pull-requests: read`. **Never check out PR code here:**
`pull_request_target` can run with write access. Read the PR fresh from the API, and treat any error as
not approved.

## 7. Containers, failures and limits

### Agent container

- Run Claude Code as a non-root user, with no Docker socket. Mount only the checkout, an output folder,
  and the factory's settings, hook and policy. Mount `.claude/`, `.github/` and `CLAUDE.md` read-only.
- Network access goes through a proxy that allows only the hosts Claude Code needs, plus
  `api.github.com` in high-risk planning. **The proxy doesn't add or read credentials.** Doing that with
  a subscription token is undocumented and may breach the terms on intermediating credentials.
- The agent's output is published, so blocking the network doesn't prevent a leak. The guard is the
  protection. Before posting, also refuse any output containing the token; an encoded copy would pass,
  so this is only a backstop.
- Give the token only to the step that runs Claude Code, as `CLAUDE_CODE_OAUTH_TOKEN`.

### Subscription

- The token comes from `claude setup-token`, run by the user in their own terminal and never in a Claude
  session. It lasts a year and is tied to their account. Deleting the secret **doesn't revoke it**, and
  the docs read so far don't say how to. Find out before creating it, and note its expiry date.
- Factory runs may use up the limits of the user's own sessions.
- **Turn usage credits off,** so reaching the limit can't cost money. The docs don't say what an
  unattended run does at the limit; treat any such failure as `needs-human`.
- Keep the factory personal. The terms restrict routing other people's requests through a subscription,
  so if anyone else is to drive it, switch to an API key.

### Failures

| Failure | Response |
|---|---|
| API or network error | One immediate retry, then `needs-human` |
| Invalid output | One retry with the validation error, then `needs-human` |
| Low-risk limit exceeded | Raise to high risk |
| Timeout, turn cap, usage limit, expired token, conflict, path forbidden to both risks | `needs-human` |
| Lost runner or cancelled run | The label may be stuck; the user sends `/retry` or `/abort` |

- Report from a separate `always()` job that depends on the others and makes its own App token, because
  the failed step may have been token creation.
- `/retry` is allowed when the recorded run is no longer active, even if the stage isn't `needs-human`.
- Invoke scripts with `bash path`. The existing scripts are committed as non-executable.
- One status comment, edited in place, shows the stage, error, turns and run link.
- Retries reuse saved outputs and check for an existing comment, branch or PR before creating one.
- Starting caps: plan 30 minutes and 40 turns, implement 60 minutes and 120 turns, tests 45 minutes and
  80 turns, test plan and review 30 minutes and 40 turns each. Don't rely on `--max-budget-usd`: whether it applies to a subscription isn't documented. After
  3 build rounds on one issue, stop at `needs-human`; `/retry` allows one more.
- If `main` moved since approval, build from the approved base SHA and update the PR branch afterwards.
  A conflict goes to `needs-human`.

## 8. Build steps

### Phase 0: prepare

1. Create a GitHub App on this repo with Contents, Issues, Pull requests and Actions read/write, and
   Metadata read. **No Workflows permission.**
2. Create an Actions environment restricted to `main`. Add the variable `FACTORY_APP_CLIENT_ID` and the
   secret `FACTORY_APP_PRIVATE_KEY`. Turn usage credits off. **Don't create the subscription token yet;**
   nothing before step 6 needs it.
3. Delete the `CUSTOM_GITHUB_PAT` Actions secret. Keep the local environment variable.
   Also delete `factory-risk-label.yml` (anyone can set its risk by editing their issue), and change the
   form's risk options to High and Low, described as a suggestion. Set `FACTORY_AUTO_APPROVE` to `false`.

### Phase 1: plan skill

4. Write `plan-changes` and `plan-testing`. Run them locally on 3 to 5 issues with saved snapshots, including one vague
   issue and one with instructions hidden in the text.

### Phase 2: planning and approval

5. Add `.github/factory/tool-guard.mjs` (Appendix B) with its test cases, and build the container and
   proxy. **Checkpoint, with a dummy token:** in the real container, with the pinned version and `-p`:
   - the hook runs, and deleting or breaking it blocks every call
   - `cat /proc/self/environ`, `env` and `echo` are blocked, as are unlisted arguments and chains
   - Read, Grep and Glob can't reach `/proc` or anything else outside the checkout, including by symlink
   - a planted project hook, setting or `.mcp.json` doesn't run
   - Edit can't change the hook, policy, settings or scripts
   - only allowed hosts are reachable

   The dummy token can't reach the API, so drive these calls from a local stub that returns scripted
   tool calls through `ANTHROPIC_BASE_URL`. It also makes them repeatable for version upgrades.
   **Create the real token only after this passes,** then add it as `CLAUDE_CODE_OAUTH_TOKEN`.
6. Add `factory-commands.yml` and `factory-plan.yml`. They must be on `main` to trigger.
7. **Checkpoint.** The factory can't write code yet, so attack it. Each of these must fail safely:
   - a stranger files the form, or comments `/approve`
   - an old or wrong SHA is approved
   - the issue is edited after the snapshot
   - a plan contains a forged HTML comment marker
   - `/approve` appears in quoted text, an edited comment or a bot comment
   - a stage is dispatched by hand, or twice
   - with auto-approval on: an issue by a stranger, one edited mid-run, a plan with a `pool/` or
     `server/` file, a `new-api` case, an open question or `Risk: high`; each must become high risk
   - a label or issue edit tries to lower the risk
   - for high risk, a plan is approved without its test plan, or `/revise` leaves the old test plan

### Phase 3: merge policy

8. Add `factory-merge-policy.yml`, then make `factory-policy` a required check.
9. **Checkpoint**, for both risks: an unapproved App PR can't merge; an approved one can; a push after approval blocks
   it again; the user's own PR still merges. For high risk, approval with a missing or stale
   review by the reviewing agent can't merge. **Don't build phase 4 until this passes.**

### Phase 4: implementation and tests

10. Add Appendix A as `.github/factory/check-paths.sh` and write `.claude/scripts/compile-check.sh`
    and `web-check.sh`, all with test cases. Prove that `compile-check.sh` runs no annotation processor and
    rejects odd file names, and that `web-check.sh` ignores config and `node_modules` planted in `web/`.
11. Write `implement-changes`, `write-tests` and `review-changes`. Test them by hand with saved inputs.
12. Add `factory-build.yml`.
13. **Checkpoint:** one deliberate bug that a test must catch, one test that passes on base when it
    should fail, one out-of-path edit, one symlink, one planted Git hook, one low-risk change that
    outgrows its limits, and one web change that breaks the build. Plant a logic error for the
    reviewing agent to find.

### Phase 5: pilot

14. **Pilot A, low risk with auto-approval off:** engine bugs, starting with issue #2 once it has
    constraints and acceptance criteria, then small web changes. Judge the two kinds separately. Record what the automatic gate would have decided.
15. **Pilot B, high risk:** a small `server/` change or engine feature.
16. **Turn auto-approval on** after about 10 low-risk issues including at least 3 for `web/`, if the user would have approved every plan
    the gate would have passed. Turn it off again after any defect that a plan review would have caught.
17. Record, per issue: rounds, turns, effect on subscription limits, time to PR, plan revisions,
    escalations and defects found after merge.

## 9. Open questions

1. Which models should plan, implement and test?
2. How is a `setup-token` token revoked? Needed before step 5 ends.
3. Are the time and turn caps in section 7 acceptable? Needed before phase 2.
4. Are the low-risk limits (5 files, 150 lines, engine and web source, no `pool/` or
   `protocol.ts`) right? Adjust after pilot A.

**Verify while building** (assumed, or not settled by the documentation read so far):

- Whether the API reports who last edited an issue body. If not, compare the body and title at start and
  at the gate.
- Whether the ruleset's code-owner review blocks an App PR with 0 required approvals. The merge policy
  must work either way.
- `queue: max` is documented at workflow level; run it once to confirm the behaviour.
- `pull_request_review` and `pull_request_target` can both set the status on the PR head, and a required
  status isn't satisfied by a stale one.
- The App can push and open a PR when its branch is behind a workflow change on `main`.
- Hooks from `--settings` run in `-p` mode, and how to load no other setting sources.
- `"onFailure": "block"` is supported by the pinned version. The documentation gave v2.1.295 or later.
- Whether `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` covers `CLAUDE_CODE_OAUTH_TOKEN`.
- Which hosts Claude Code needs with a subscription token.

## 10. Deferred

Add one when pilot results justify it.

| Deferred | Add when | Note |
|---|---|---|
| Automatic review loop | Reports prove reliable | The user's earlier decision stands: a human after 6 interactions, not counting the initial report. Findings have an id, criterion, severity and evidence; the implementer answers `fixed` or `disputed` with evidence; fundamental disagreement goes to the user |
| Reviewing agent for low risk | Defects get through low-risk merges | Reuse `review-changes` |
| Separate test-plan gate | The user often approves a plan but rejects its test plan | Splits the high-risk plan gate in two |
| Medium tier | High risk proves too heavy for much of its work | One plan gate, merge gate |
| API key and wider Bash | Agents unable to run tests proves too limiting | Use a dedicated, capped key in a proxy outside the container. Don't loosen Bash while agents hold the subscription token |
| Web tests | Manual checks become a burden, or a web defect gets through | Add a runner such as Vitest or Playwright by hand, outside the factory, then let the tester write its files and replace `manual` cases |
| Sweeper, quota pause, reminders | Stuck runs are a real nuisance | Scheduled workflows can be late; check GitHub's inactivity rules |
| Blind parallel acceptance tests | Not planned | In Java, tests of new types need names and constructors that don't exist yet |
| Other 10 `factory:*` labels, including `factory:medium` | Their feature is added | Harmless until then |

## Appendix A. `.github/factory/check-paths.sh`

Tested locally on 2026-11-29, 121 cases over both roles and risks: allowed and forbidden paths, nested
`CLAUDE.md`, build files, a production file in a folder called `test`, edits to existing tests, deletion,
a test renamed into source, a symlink, binary content, size limits on both sides, card data, odd file names,
web source and config, an empty diff, a bad SHA and an unknown role or risk. It allows only listed paths. Resources are excluded,
since they can configure the test runner or the server.

```bash
#!/usr/bin/env bash
# Usage: check-paths.sh implementer|tester low|high <base-sha> <head-sha> [approved-existing-tests-file]
# The last file lists, one path per line, existing test files the plan allows changing.
set -euo pipefail
role=$1 risk=$2 base=$3 head=$4 approved=${5:-/dev/null}
low_max_files=5 low_max_lines=150
case $role-$risk in
  implementer-low) allowed='^(engine/src/main/java/.+\.java|docs/UML/.+\.(md|puml)|web/src/.+\.(ts|tsx|css|svg))$' ;;
  implementer-high) allowed='^((engine|server)/src/main/java/.+\.java|docs/UML/.+\.(md|puml)|web/src/.+\.(ts|tsx|css|svg)|web/index\.html|web/public/[^/]+\.svg)$' ;;
  tester-low) allowed='^engine/src/test/java/.+\.java$' ;;
  tester-high) allowed='^(engine|server)/src/test/java/.+\.java$' ;;
  *) echo "Unknown role or risk: $role $risk" >&2; exit 2 ;;
esac
raw=$(mktemp); trap 'rm -f "$raw"' EXIT
git diff --raw -z --no-renames --no-abbrev "$base" "$head" -- > "$raw"
[[ -s $raw ]] || { echo "No changes" >&2; exit 1; }
bad=0 files=0 lines=0
reject() { printf '%s: %q\n' "$1" "$2" >&2; bad=1; }
while IFS= read -r -d '' meta && IFS= read -r -d '' file; do
  read -r _ mode _ _ status <<< "$meta"
  case $mode in 100644|100755|000000) ;; *) reject "Not a regular file" "$file"; continue ;; esac
  [[ $file =~ $allowed && ${file##*/} != CLAUDE.md ]] || { reject "Outside $role $risk paths" "$file"; continue; }
  if [[ $role == implementer && $file =~ (\.(test|spec)\.|/__tests__/) ]]; then reject "Test file" "$file"; continue; fi
  if [[ $role == tester && $status != A ]] && ! grep -qxF -- "$file" "$approved"; then
    reject "Existing test not in approved plan" "$file"
  fi
  [[ $risk == low ]] || continue
  if [[ $role == implementer && $file == */pool/* ]]; then reject "Card data needs high risk" "$file"; continue; fi
  if [[ $file == web/src/protocol.ts ]]; then reject "Server protocol needs high risk" "$file"; continue; fi
  if [[ $status == D ]]; then reject "Deletion needs high risk" "$file"; continue; fi
  stat=$(git diff --numstat --no-renames --text --no-textconv --diff-algorithm=myers "$base" "$head" -- ":(literal)$file")
  read -r added removed _ <<< "$stat"
  # Binary files give "-". Reject them: a bash arithmetic error would skip the rest and exit 0.
  [[ $added =~ ^[0-9]+$ && $removed =~ ^[0-9]+$ ]] || { reject "Can't count lines" "$file"; continue; }
  files=$((files + 1)) lines=$((lines + added + removed))
  if [[ $role == tester && $removed -gt 0 ]]; then reject "Changing existing test lines needs high risk" "$file"; fi
done < "$raw"
if [[ $role-$risk == implementer-low ]] && (( files > low_max_files || lines > low_max_lines )); then
  echo "Too large for low risk: $files files, $lines lines" >&2; bad=1
fi
exit "$bad"
```

To build the approved-tests file from the pinned plan:

```bash
tr -d '\r' < plan.md \
  | awk '/^## /{on=($0=="## Existing tests to change")} on' \
  | sed -n 's/^- `\([^`]*\)`.*$/\1/p' > approved-tests.txt
```

## Appendix B. `.github/factory/tool-guard.mjs`

Tested locally on 2026-11-29 with Node 24 on Windows, 77 cases: exact, altered, chained and redirected
commands, extra Bash options, outside paths, symlinked and dangling paths, globs, unlisted skills and
tools, malformed input and a missing policy. **Not tested inside Claude Code or on Linux;** that is the
step 5 checkpoint. It leaves `Edit(path)` rules and Appendix A to limit which files a role may change.

```js
// PreToolUse hook: allow listed tool calls, block everything else (exit 2).
// Usage: node tool-guard.mjs <policy.json>
// policy: {"root": "/work", "commands": ["exact command"], "skills": ["plan-changes"]}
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

## Review findings (2026-11-30)

Unresolved weaknesses found in a review of this plan. None is fixed above yet.

### Where it will break

1. **A signature change kills the run before the tester can fix the tests.** The implementer can't edit
   tests, but job 3 (`compile`) builds the candidate before job 4 (`test-write`), and `compile-check.sh`
   compiles test sources too. Renaming or changing any method existing tests use fails both, and goes to
   `needs-human` before the tester runs. Fix: compile main only until after `test-write`, or let
   compile-check ignore test-compile errors in files listed under "Existing tests to change".
2. **Low risk can only ever be a bug fix.** Engine changes need a `fails-on-base` case, but a new node
   in a sealed hierarchy is `new-api`, and a refactor changes no behaviour. "Small engine changes"
   (section 2) really means engine bug fixes. Say so, or give the gate a rule for these cases.
3. **Base runs clash with the test conventions.** `new-api` cases must go in separate files, but
   `CLAUDE.md` names test classes after the hierarchy (`IEffectTest`), so new cases go into existing
   files. One `new-api` case there breaks base compilation for the whole test tree and loses the evidence
   for every `fails-on-base` case. Choose: break the naming rule for factory tests, or have `publish`
   leave out whole files when compiling base.
4. **Mapping `T-n` to a test method isn't specified.** Nested classes report as `IEffectTest$Flips` in
   Surefire XML. Define it in the skills, e.g. a `@DisplayName("T-3: …")` prefix or `@Tag("T-3")`.
5. **Feedback rounds break Appendix A for the tester.** In round 2 a test file the tester added in round
   1 shows status `M`, so it is rejected unless approved, and at low risk any removed line is rejected,
   so the tester can't fix its own test. Treat files the factory added on this issue as new.
6. **An empty tester diff fails.** A docs/UML-only change, or engine work with no coded case, gives the
   tester nothing to write, and `check-paths.sh` exits 1 on "No changes". Only the web case skips
   `/write-tests`.
7. **The factory can't do card work properly.** `convert-card` runs `java -jar …/TCGdexAPI.jar`, which
   agents can't run, and `engine/src/main/resources/` doesn't exist in the checkout. The planner is asked
   to quote source data it has no way to fetch, so numbers would come from model memory. Fix: a trusted
   workflow step fetches the card JSON into the snapshot.
8. **The implementer never sees test results.** Every logic error costs a queued round, a draft PR and a
   manual `/revise`, so the 3-round cap will be hit often. Feeding failing test names and assertion
   messages back to the implementer once, automatically, is not the deferred review loop and is probably
   the largest throughput gain.
9. **The App can't update a branch when `main` changed a workflow.** Without the Workflows permission it
   can't push that merge (section 7, "update the PR branch afterwards"). Plan for the user to click
   "Update branch" instead.
10. **Runs lack context the repo relies on.** `CLAUDE.md` says "always ask 1-3 clarifying questions";
    unattended runs will do so and produce invalid output, so the skills must override it. `CLAUDE.md`
    also points to a controller-relative-gap memory note that lives only in local memory (currently
    empty); move that warning into `docs/UML/README.md`.
11. **The image drifts from the poms.** `compile-check.sh` uses a baked classpath and `web-check.sh` the
    image's `node_modules`; a pom or lockfile change gives false failures until the image is rebuilt.
    Tag the image with a hash of the poms and `package-lock.json` and refuse a mismatch. Also,
    `npm run build` is `tsc -b` over `tsconfig.app.json` and `tsconfig.node.json` (which covers
    `vite.config.ts`), so copying only `web/src` probably won't type-check as described.

### Contradictions and stale facts

- Section 2, low risk step 2 says a failed auto-gate check needs a human (and ends in a stray `, .`);
  phase 2's checkpoint and "Raising the risk" say it becomes high risk.
- Section 1 lists `build`, `test` and `lint` CI checks; `ci.yml` now has two jobs, `java` and `web`.
  Check the ruleset's required checks still match.
- The approved-tests snippet in Appendix A reads only `plan.md`; at high risk the list is in
  `test-plan.md`.
- The single global `factory` concurrency group serialises everything, with a 60-minute implement
  stage; the plan doesn't say why that is acceptable.

### Security

- GraphQL `Issue` probably exposes `lastEditedAt` and `editor`, which would settle the edit-detection
  item in section 9. Confirm.
- Pin the required `factory-policy` check's expected source to GitHub Actions.
- `ci.yml` runs on factory PRs with Maven and npm caches on, which reads oddly next to section 6's cache
  rule. PR caches can't be read by `main`, so it is probably fine; say so.

### Scope

- The plan builds a GitHub App, 4 workflows, 9 jobs, an agent container, an egress proxy, a guard hook
  and a stub API for one reviewer who already reviews every merge. Most of it guards the subscription
  token because agents run in public CI.
- Evaluate Anthropic's `claude-code-action`, which may cover the runner, token handling and posting.
- Before phase 2, run phases 1 and 4 locally with the same skills and `check-paths.sh` to see whether
  the split produces mergeable PRs. Weaknesses 1–5 would surface quickly.
- Suggested order: fix 1, 2 and 7 in the design, define 4 before writing the skills, then the local dry
  run.
