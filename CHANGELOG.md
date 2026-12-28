# Changelog

This changelog follows [Common Changelog](https://common-changelog.org/).

The canonical version is the `Version:` header in `ai-workflow.md`. Every bump of that header requires a matching entry here; the pre-push hook enforces this.

Every `### Removed` bullet must lead with the removed path as a backticked token (`` - `path/to/thing` — explanation``), one removed path per bullet. The update path reads these to know which installed files to delete from a target repo, so the format must stay machine-extractable. `scripts/check-changelog-removals.sh` enforces this (factory-only validation; it is not shipped to target repos).

## 5.42.2 - 2026-12-28

Validation passes, and pushes are possible, on a Mac whose `bash` is the system's own version 3.2.

### Fixed

- `.ai-policy/scripts/tree-fingerprint.sh`: computes the fingerprint under bash 3.2, where it stopped with an error, so no validation pass could be recorded and every push was refused ([#463]).
- `.ai-policy/scripts/test-unsmithed-prose-hook.sh`: passes under bash 3.2, where 29 of its 46 cases failed because the test sent the hook no input ([#463]).

### Changed

- `.ai-policy/scripts/project-validation.sh`: where `/bin/bash` is not the default `bash`, runs `test-unsmithed-prose-hook.sh` and `test-validation-state.sh`, which covers the fingerprint, a second time with it ([#463]). The existing bash 3.2 syntax check passed both faults, since each shows only when the script runs.

[#463]: https://github.com/philippe-ths/ai-coding-workflow/issues/463

## 5.42.1 - 2026-12-28

More correct commands that push, or open or edit a pull request, go through with other commands beside them. The two hooks read a command as one string, so they took `--base main` on a later command for the push target, a `;` for part of a file name, and a multi-line body for a missing one.

### Fixed

- `.ai-policy/hooks/known-commands.awk`: new; reads a command only when every part of it is a listed command with listed options and plain values, and says nothing about any other ([#466]). Add a command or option to its list only when it cannot rewrite a pull request body file, move to another branch, or run another command.
- `.ai-policy/hooks/check-pr-verification.sh`: when that reader recognises the whole command, judges each `gh pr create` and `gh pr edit` on its own body, including a multi-line one, one on standard input, and one the same command writes with a `cat` here-document ([#466]). Where that file already exists, both the old and the new text must pass, since the write can fail. A body in `"$(cat <<'EOF' ...)"` is read only where the shell is `zsh`, since `bash` 3.2 can run text inside one. Any other command is decided as before.
- `.ai-policy/hooks/block-protected-branch-bash.sh`: when that reader recognises the whole command, judges each push on its own arguments, so text in a later command is not taken for a branch, and a push to a protected branch does not pass because it is quoted, followed by a `;`, or names a tag as well ([#466]). Any other command is decided as before.
- Both hooks: when a command is not recognised, a refusal over the body or the push target adds that the rest of the command may be the cause, and to run the push or the pull request command on its own ([#466]).

### Changed

- `.ai-policy/hooks/block-protected-branch-bash.sh`: standing on a protected branch, a push that names another branch beside a tag is refused, as a push of that branch alone already was ([#466]).
- `.ai-policy/hooks/check-pr-verification.sh`: a recognised command that only mentions `gh pr create` or `gh pr edit` in its text is no longer refused ([#466]).

[#466]: https://github.com/philippe-ths/ai-coding-workflow/issues/466

## 5.42.0 - 2026-12-28

A new git worktree of a target starts with the same checks as its main checkout. The installed files are gitignored there, so until now a worktree began without them, and every agent hook and git hook in it silently did nothing.

### Added

- `.githooks/post-checkout` and `.ai-policy/scripts/provision-worktree.sh`: a worktree made with `git worktree add` gets the workflow files its main checkout has and it lacks ([#464]). Nothing already there is overwritten, the recorded validation pass and local settings stay behind, files the branch does not ignore are counted in a warning rather than copied, and a failure never stops the worktree being made. Run the script by hand with a worktree's path to repair an existing one.
- `scripts/install.sh`: writes a managed block of the installed paths to the target's `.worktreeinclude`, which Claude Code reads when it makes a worktree itself, since it does not run the git hook. The file is hidden through `.git/info/exclude`, so no target gains an uncommitted change, unless the target already tracks its own.

### Changed

- `scripts/install.sh`: keeps a target's own `.githooks/post-checkout` and gives the line that wires it in, and `scripts/update.sh` passes that note on.
- `.ai-policy/hooks/check-hidden-clutter.sh`: does not count the installer's own exclude entry.

[#464]: https://github.com/philippe-ths/ai-coding-workflow/issues/464

## 5.41.1 - 2026-12-18

### Fixed

- `.ai-policy/hooks/block-unsmithed-prose.sh`: parses under macOS `/bin/bash` 3.2, which closed a command substitution at a `case` pattern's `)` and failed every Bash, Write and Edit call wherever the hook ran under it ([#461]).
- `.ai-policy/scripts/project-validation.sh`: also parses each policy script with `/bin/bash` where present, so a syntax error only bash 3.2 sees fails validation ([#461]).

[#461]: https://github.com/philippe-ths/ai-coding-workflow/issues/461

## 5.41.0 - 2026-12-02

Agents stop leaving comments in code that a later session would read as current fact. A commit whose added lines of Python, JavaScript, TypeScript, shell, Go or YAML carry any comment other than a tool directive is refused, so the reason for a change lives in the commit, pull request or issue instead.

### Added

- `.ai-policy/scripts/check-code-comments.sh` and `.ai-policy/scripts/code-comments.awk`: the pre-commit hook refuses a commit whose added lines of Python, JavaScript, TypeScript, shell, Go or YAML carry a comment other than a tool directive (shebang, linter, type-checker or bundler annotation, SPDX licence line), each in its bare form with no words after it and at most 100 characters; docstrings count as comments ([#453]). Comments on unchanged lines, moved files, lines a merge brings in from the other branch, generated files (`@generated`, `Code generated ... DO NOT EDIT.`, Django, protobuf and gRPC headers), `migrations/` and `alembic/versions/` folders, `*.min.js`, and `vendor/`, `node_modules/` and `third_party/` pass. An edited line is judged as new, its comment included. Nothing in `policy.env`, the environment, git config or attributes widens the allowed set, and a scan that fails refuses the commit. Other languages are covered by the `ai-workflow.md` rule alone; known misses are tracked in [#459].

### Changed

- `ai-workflow.md`: Never Do forbids code comments other than tool directives, and says where the reason for a change goes instead.
- `.githooks/pre-commit`: runs the comment check after the protected-branch check.
- `.claude/skills/aiw-ground-truth/SKILL.md` and its `.agents/skills/` copy: synthetic fixtures, test setup and provenance are marked by name, a sidecar, frontmatter or a manifest, never in a code comment.
- `.claude/skills/aiw-performance-profiling/SKILL.md` and its `.agents/skills/` copy: a latency test states its tolerance as a named constant.

[#453]: https://github.com/philippe-ths/ai-coding-workflow/issues/453
[#459]: https://github.com/philippe-ths/ai-coding-workflow/issues/459

## 5.40.0 - 2026-12-02

The done gate's judgement of whether the work is correct and whether it is what was asked now comes from two agents that did not write the change, reported side by side. Each Standard or Full task spends one more strongest-tier reviewer than before, the request reviewer runs the deliverable itself, and a fix after a finding reruns each reviewer it touched as a fresh agent.

### Changed

- `.claude/skills/aiw-verification/SKILL.md` and its `.agents/skills/` copy: the refuting pass runs as two fresh-context reviewers in parallel, one for whether the change is correct and one for whether it is what was asked, with their findings reported separately in the pull request ([#451]). The correctness reviewer also hunts code that does not do what it claims and consumers part 1 missed, and runs any mutation check in its own worktree; a change that alters no behaviour skips only the correctness reviewer.
- `.claude/skills/aiw-validation/SKILL.md` and its `.agents/skills/` copy: the request reviewer, not the agent that wrote the change, meets the deliverable and answers validation's questions; the author answers them only at the Light tier, and a no from the reviewer stops the work rather than being tracked.
- `.claude/skills/aiw-github/SKILL.md` and its `.agents/skills/` copy: the pull request body carries each refuting reviewer's findings under its own heading.
- `.claude/skills/aiw-housekeeping/SKILL.md` and its `.agents/skills/` copy: a move or delete that touched the deliverable is re-met by a fresh request reviewer wherever the refuting pass ran.
- `.claude/skills/aiw-orchestration/SKILL.md` and its `.agents/skills/` copy: both refuting reviewers get the strongest tier.

[#451]: https://github.com/philippe-ths/ai-coding-workflow/issues/451

## 5.39.2 - 2026-12-02

### Fixed

- `.ai-policy/hooks/block-protected-branch-bash.sh`: reads the branch from the session's cwd in the hook input rather than the directory the hook runs in, so a session in a git worktree on a feature branch can commit and push it, and one in a worktree on a protected branch is blocked ([#447]).

[#447]: https://github.com/philippe-ths/ai-coding-workflow/issues/447

## 5.39.1 - 2026-11-30

### Fixed

- `.ai-policy/scripts/test-unsmithed-prose-hook.sh`: the Codex and Claude Code registration checks skip when that tool's directory is absent, so validation no longer fails, and blocks every push, in a repository installed without Codex ([#445]).

[#445]: https://github.com/philippe-ths/ai-coding-workflow/issues/445

## 5.39.0 - 2026-11-18

A change whose effect runs through a model can now be tested by the workflow itself: old against new on varied cases, against a bar set first, ending in works, does not work, or cannot be tested this way, without the human judging outputs.

### Added

- `.claude/skills/aiw-eval/SKILL.md` and its `.agents/skills/` copy: when an eval is worth running, what to count, and where an agent designing its own eval goes wrong ([#435]).
- `.ai-policy/eval/harness.py`: gates that cannot be skipped or reordered (freeze, context, scorer, pilot, run, report). The eval and every file it uses are locked before any run, a change to one voids every gate, and a change reworked after its results were seen is refused until it has fresh cases; the scorer, and each judge alone, is measured on known answers before use; the pilot stops an eval the old version already passes, and prints the first real outputs to be read; the run stops once no remaining case can change the verdict; private details are replaced before an output is saved or judged, and the report says when an arm was told who the human is. The report also shows what the harness takes on the agent's word: the human's recorded agreement and the design review. Needs `python3`.
- `.ai-policy/eval/judges.py`, `panel.json`, `judge-prompt.md`, `jev_vote.py` and `.ai-policy/jev/questions/eval-judge.json`: a panel of judges from three providers (Claude, Codex, Jev), each given the rule and the output and nothing else. An output the judges split on reaches the human only when the verdict turns on it, at most five, without the arm named.

### Changed

- `ai-workflow.md`: `aiw-eval` joins the conditional skills, loaded when the effect of a change runs through a model.

[#435]: https://github.com/philippe-ths/ai-coding-workflow/issues/435

## 5.38.1 - 2026-11-17

A background task finishing no longer counts as the human speaking, so a write to agent-read prose is not blocked again when `aiw-prompt-smith` was already loaded for the human's last message.

### Fixed

- `.ai-policy/hooks/block-unsmithed-prose.sh`: transcript lines Claude Code writes on the system's behalf, marked by a non-human `origin.kind` such as a task notification, another agent's message or an automatic continuation, whether they arrive between turns or mid-turn, no longer reset the window a skill load counts in ([#433]).

## 5.38.0 - 2026-11-17

A file later agents read as instructions can no longer be written until the agent has loaded `aiw-prompt-smith` since the human last spoke, so a recorded preference or rule is written as a general instruction rather than as the incident that prompted it.

### Added

- `.ai-policy/hooks/block-unsmithed-prose.sh`: a `PreToolUse` hook for Claude Code (file tools and Bash) and Codex (Bash) that blocks a write to agent-read prose unless the session transcript shows `aiw-prompt-smith` loaded since the human's last message or the last compaction. It covers the skill and agent directories, entry points and their `@` includes, `project-context.md`, `project-checks.md`, `north-star.md`, any `CLAUDE.md`, `AGENTS.md` or `SKILL.md`, and outside the repository `~/.aiw/`, user-level skills, agents and commands, and Claude memory. Shell writes are matched on the command string. Not registered for VS Code Copilot. A preference written as "When Phil asks for a new method or system (e.g. pricing)", with the human's quoted words, was read as a pricing rule, and the agent had not loaded the skill whose description covered the file ([#430]).

### Changed

- `.ai-policy/hooks/lib-agent-read-paths.sh`: the `@` include resolver moves out of `check-pr-verification.sh` so both hooks find agent-facing prose the same way ([#430]).

## 5.37.0 - 2026-10-27

A working preference the human states once now holds in their later sessions and in every repository using the workflow, kept in one file they can read and edit.

### Added

- `.ai-policy/hooks/load-preferences.sh`: a `SessionStart` hook for Claude Code and Codex that loads `~/.aiw/preferences.md` into every session, after compaction too in Claude Code, and is silent when the file is absent or empty. Not registered for VS Code Copilot, whose profile registers no session-start hook; Codex runs it, but whether its output reaches the model is unverified ([#419], [#424]).

### Changed

- `ai-workflow.md`: a working preference the human states is written down before the agent says it will follow it, and the agent says where: `project-context.md` when it holds only in that repository, otherwise `~/.aiw/preferences.md`. A field review of 5.35.0 found the same preference restated in two repositories, and one promised "from now on" broken six days later with no memory written ([#419]).

## 5.36.0 - 2026-10-27

When the human says delivered work is wrong, the agent is now asked, on that message, whether it contradicts a "done" claim, and sent to `aiw-failure-analysis` before any fix when it does.

### Added

- `.ai-policy/hooks/ask-contradiction.sh`: a `UserPromptSubmit` hook for Claude Code and Codex that adds a short note to every human message: if it says delivered work, or a result the agent said was done, is wrong, still broken, unchecked or not what was asked, load `aiw-failure-analysis` before any other step; otherwise carry on without mentioning it. A field review of 5.35.0 labelled 32 of 608 human messages as such contradictions, and the skill loaded after 1 of them. Not registered for VS Code Copilot, where whether a prompt hook's added context reaches the agent is unverified ([#370]).

## 5.35.3 - 2026-10-27

`aiw-github` now says how to pass a pull request body file so the hook can read it on the first try.

### Changed

- `aiw-github`: write the body file outside the working tree with a file-writing tool, in a call of its own, and pass its literal path, because the hook reads it before the command runs. A field review of 5.35.0 counted 28 blocks over these two mechanics across target repos ([#415]).

## 5.35.2 - 2026-10-27

The agent's first reply now answers the human instead of opening with a line saying it has read the workflow files.

### Changed

- `CLAUDE.md`, `AGENTS.md`, `.github/copilot-instructions.md`: dropped the instruction to confirm having read `ai-workflow.md` and `project-context.md`. Agents read it as an instruction to tell the human, so a field review found the confirmation in replies across target repos. A headless probe showed it in 4 of 4 runs before the change and 0 of 4 after, and Codex still read both files. Claude Code loads them through the `@` lines and the other entry points still say to read them first ([#416]).

## 5.35.1 - 2026-10-27

The `## Request` section of a pull request now reads on its own: each quoted reply sits beside the question or issue it answered, so the human can compare what they asked with what changed without going back to the conversation.

### Changed

- `aiw-github`, `aiw-issue-creation`: a quoted reply or pointer ("yes", "a) (Recommended)", "let's do #371") carries what it answered, written unquoted beside it, and the pull request quotes only words about its own task ([#413]).

## 5.35.0 - 2026-10-14

The human can now shape a request with the agent before it is planned: the agent shows mockups, directions or samples of the finished result until they pick one, and the pick, with their reason in their own words, is recorded on the issue and checked against at handover. When the agent cannot say what done looks like for a request, it offers this in one line and waits for the answer before filing the issue.

### Added

- `aiw-shape`: opt-in skill that shapes a request by showing things to react to rather than asking questions, keeps spikes in scratch space and uncommitted, ends on the human's pick and a one-line definition of done, and records the shape in a new issue's body or a `## Shape` comment on an existing one ([#408]).

### Changed

- `ai-workflow.md`: Task Flow step 1 offers `aiw-shape` when done is unclear for a request the human made, and waits before task start ([#408]).
- `aiw-github`, `aiw-planning`, `aiw-validation`: the done line the human OK'd in a `## Shape` on the issue, with their quoted pick and reason, joins the request; planning takes it as the deliverable and validation checks the result against it ([#408]).

## 5.34.0 - 2026-10-14

In a long-lived project the agent now notices, at session start, large files that are still growing, and files an upkeep issue to split each, so the accretion no single task owns gets an owner before it needs a rewrite. A project can declare its horizon in `north-star.md`; one declared one-shot is spared the note.

### Added

- `.ai-policy/hooks/check-file-growth.sh`: SessionStart note naming committed text files of 1,000+ lines that grew by 50+ lines over the last 50 commits, having the agent file an `aiw:upkeep` issue to split each one without changing behaviour; silent under `Horizon: one-shot`, in young repositories, and for lockfiles and changelogs. Thresholds are `FILE_GROWTH_*` in `.ai-policy/policy.env` ([#405]).
- `aiw-north-star`: `north-star.md` carries a `Horizon: one-shot` or `Horizon: long-lived` line beside the goal, asked for in the interview; absent means long-lived ([#405]).
- `aiw-housekeeping`: the audit includes large growing files, handled as the growth note says rather than as rows to approve ([#405]).

### Changed

- `aiw-issue-creation`: `aiw:upkeep` covers the project's structure too, such as a growing file split without changing behaviour, but not a change to an interface others rely on ([#405]).
- `aiw-upkeep`: a behaviour-preserving split reaches only the file and this repository's imports of it, so updating importers across areas does not make it direction ([#405]).

## 5.33.0 - 2026-10-14

A pull request now quotes the human's own words under `## Request`, beside the result, and is blocked without them, so work that passes the agent's summary of a request but misses the request is in front of the agent and the human at once.

### Added

- `.ai-policy/hooks/check-pr-verification.sh`: blocks a pull request body with no `Request` heading, or with no `>` quote line under it other than a bare "none"; fenced blocks and HTML comments do not count ([#371]).
- `aiw-github`: at task start, gather the human's words verbatim and add any that exist only in the conversation, and later corrections, to the issue as comments; the pull request body quotes them under `## Request` ([#371]).
- `aiw-issue-creation`: an issue filed from the human's request quotes their words exactly under `## Request` ([#371]).

### Changed

- `aiw-validation`, `aiw-verification`, `aiw-planning`, `aiw-upkeep`: the request is the human's words as `aiw-github` gathers them; validation's line says how the result met the `## Request` section, the refuting pass is briefed with those words labelled as the request, and an agent-drafted issue's goal is a reading of them ([#371]).

## 5.32.0 - 2026-10-14

A pull request body describes the change under "What changes for the user", in that user's terms, so the human can judge the effect without translating a list of files.

### Added

- `aiw-github`: pre-pull-request readiness confirms the body's account of the change is a section headed "What changes for the user", in that user's terms, with no separate file list ([#402]).

## 5.31.5 - 2026-10-13

Failure analysis now recognises non-convergence as its trigger, so an agent the workflow sends there for it does not conclude the stop does not apply.

### Fixed

- `aiw-failure-analysis`: non-convergence (attempts that repair one surface while reopening another, or repeat an approach without new evidence) beyond the one fix and smaller retry a failed loop gets is a trigger though nothing was declared done; the audit is run against the plan, skipping the audits that examine a sign-off ([#251]).

## 5.31.4 - 2026-10-13

An upkeep run that finishes part of an issue and leaves the rest to the human no longer leaves that rest for the next unattended run.

### Fixed

- `aiw-upkeep`: a run that leaves part of an issue to the human, whether it stopped or finished the rest, swaps `aiw:upkeep` for `aiw:direction` and comments what remains and where the work is; a pull request that does not complete its issue refers to it without a closing keyword. `aiw-github`: post-merge cleanup closes the issue only if the pull request completed it ([#341]).

## 5.31.3 - 2026-10-13

A ceremony judge that did not act no longer reads as having answered, and its run log keeps the probabilities behind each answer.

### Fixed

- `.ai-policy/jev/ask.py`: when `act` is false, `answer` is null and the likeliest level is reported as `lean`; each run log row records `lean` and the per-level `probabilities`. `aiw-planning` reports a judge that did not act as no answer, with its lean and confidence ([#340]).

## 5.31.2 - 2026-10-13

The session-start clutter note no longer fires on every session where Claude Code runs.

### Fixed

- `.ai-policy/hooks/check-hidden-clutter.sh`: entries in a tool-managed block of `.git/info/exclude`, headed by its marker comment (`# claude-code-runtime`), no longer count toward the threshold when they carry the tool's own `**/.claude/` prefix; entries a person added, including ones appended straight after the block, still do ([#364]).

## 5.31.1 - 2026-10-13

Validation now syntax-checks every policy-layer script; before, a syntax error in any script but the first passed.

### Fixed

- `.ai-policy/scripts/project-validation.sh`: runs `bash -n` once per file across `.ai-policy/scripts`, `.ai-policy/hooks` and `.githooks`, naming each file that fails; one call over all of them checked only the first ([#391]).

## 5.31.0 - 2026-10-13

The agent works in small loops: one change, the check that covers it, a commit. A loop that fails returns to the last commit instead of being patched on top of. Commits are checkpoints, so a fresh install no longer requires a validation pass to commit; the full checks run at the start of a task and before push, which still requires a pass.

### Changed

- `ai-workflow.md` Task Flow step 4: work in small loops that each end in a checked commit; a loop whose check fails gets one fix, then returns to the last commit and retries smaller. Nothing inside a loop is claimed done; a committed loop that later proves wrong is a contradicted "done" claim. The full checks run at the planning baseline and the done gate; between them each loop runs only its own check ([#390]).
- `ai-workflow.md` The Human is Responsible For: after a failed loop, discarding that loop's own uncommitted changes to return to the last commit no longer needs approval, provided the tree was clean when the loop began ([#390]).
- `.ai-policy/policy.env`: `REQUIRE_VALIDATION_BEFORE_COMMIT` ships as `false`. The file is seeded, so an existing target keeps its own value; set it to `false` to commit per loop without a validation run each time ([#390]).
- `aiw-github`: commits happen at the end of each loop, staging the files the loop changed by name; push and pull request still wait for the done gate. `aiw-failure-analysis`: the one fix a failed loop gets, and returning to the last commit, are not contradicted "done" claims. `aiw-upkeep`: a stopped run pushes its branch only if validation passes on its commits. `aiw-verification`, `aiw-housekeeping`, and `aiw-planning` no longer assume the work is uncommitted at the done gate ([#390]).

## 5.30.0 - 2026-10-13

Messages to the human follow the register they have asked for in their wording, and a question leads with the recommendation; on a small probe, decision messages came out 4 to 16% shorter.

### Changed

- `ai-workflow.md` Build and Teach: where the human has stated how to write to them, that register governs the wording; the recommendation, the why, and the concept name are kept, and grammar goes before any of them ([#385]).
- `ai-workflow.md` Asking for Guidance: a question leads with the recommendation and its reason, then the options with what each costs or risks; the fixed four-part format, which put the recommendation third, is gone. `aiw-verification` puts its accept, wait, or narrow choice the same way ([#385]).

## 5.29.0 - 2026-10-13

The agent no longer stops mid-work on a fixed list of "ask first" items. A change that breaks what others rely on is a direction decision and reaches the human as one, installing a dependency is the human's to approve, and weaker verification evidence is a choice put to them in the pull request.

### Changed

- `ai-workflow.md`: the Ask First section is gone. Asking for Guidance says a change to a recorded constraint or contract, a schema, sync behaviour, or a public interface turns on direction, and that a direction decision the north-star does not settle stops the work it affects until the human answers, in the plan or during implementation; The Human is Responsible For adds approving a new dependency, since it brings in third-party code ([#382]).
- `aiw-verification`: when the committed verification method cannot run, the agent gathers what it can and puts accept, wait, or narrow to the human in the pull request, rather than stopping the work ([#382]).
- `aiw-housekeeping`: removing what something outside the repository could refer to is a direction decision rather than an Ask First item ([#382]).
- `aiw-upkeep`: its Ask First references name a direction decision, a new dependency, and the human's items instead ([#382]).

## 5.28.0 - 2026-10-13

A plan reaches the human before work starts only when it holds a decision of taste or direction; otherwise the agent states it, works, and the human judges plan and work together at the pull request.

### Changed

- `ai-workflow.md` Task Flow step 3 and `aiw-planning`: the plan is stated and the work proceeds at every tier; a taste or direction decision that `north-star.md` does not settle, including aiming deeper than the request, is agreed with the human before what depends on it is built. The separate `aiw-upkeep` exception goes, since it is now the rule ([#384]).
- `aiw-github`: the pull request body states the plan's approach and each direction decision with who settled it, since that is where the human now judges the plan ([#384]).
- `aiw-planning` feedback on a plan: the revised plan is stated and work proceeds, unless the feedback raised a direction decision; `ai-workflow.md` Build and Teach keeps reasoning in a plan only where it puts a decision to the human; `aiw-orchestration` states a non-solo shape where the human can interrupt it, rather than waiting for agreement ([#384]).

## 5.27.0 - 2026-10-13

`ai-workflow.md` carries only what an agent needs before any skill has loaded, so it costs about 1,400 fewer tokens in every session (about 3,510 to 2,100).

### Changed

- `ai-workflow.md`: a line stays only if an agent with no skill loaded would act wrongly without it and no skill description or hook already makes that happen. Task Flow drops the paragraphs on `north-star.md`, `project-context.md`, the housekeeping audit, and `aiw-init`, which their skills and the entry points already route; a missing north-star and the `aiw-upkeep` plan exception move into steps 1 and 3. Always Do keeps non-convergence, uncertain readings, and resolve-or-track, and drops the verification, deliverable, and organisation items the done gate's skills own. Never Do drops the duplicate-test rule `aiw-testing` owns. Resource Discipline, Build and Teach, and The Human is Responsible For keep their rules in fewer words, except that the end-impact line for plans and pull requests is left to `aiw-planning` and `aiw-validation`, and the human's duty to interrupt is left to Task Flow step 4 ([#376]).
- `ai-workflow.md` First Principles: the undefined "spec" becomes the human's request, and a run of the system wins over a reading of the code ([#376]).
- `ai-workflow.md` The Human is Responsible For: the human judges whether the result is good, and getting it to that judgement, verified, validated, and checked as far as the agent can see, is the agent's ([#376]).
- `ai-workflow.md`: the Non-Functional Dimensions section is gone; `aiw-performance-profiling` and `aiw-security-testing` carry their own triggers and their automated-first rule ([#376]).
- `aiw-init`: its description also routes asking whether everything still works, which the cut Task Flow paragraph had carried ([#376]).
- `aiw-testing`: the rule against duplicate tests keeps the wording Never Do had, a failure mode an existing case already covers ([#376]).

## 5.26.0 - 2026-10-13

`project-context.md` records what an agent would get wrong without being told, not a map of the repository, so it costs far fewer tokens in every session. To shrink an existing file, ask the agent to refresh the project context.

### Changed

- `aiw-project-context-management`: the file keeps a line only when an agent would do something wrong without it and cannot learn it from the code in one step. Its sections are Product Summary, Constraints, Build and Validate, Domain Terms, and Maintenance; the structure, architecture, and dependency sections are gone, the scan looks for requirements rather than walking the tree, the budget falls from 6000 to 2000 tokens, and a refresh rewrites an overview-shaped file to the new shape ([#375]).
- `ai-workflow.md`: the Ask First rule that pointed at project context now covers changing a constraint or contract it records, since the file no longer documents architecture or patterns; `AGENTS.md` and `.github/copilot-instructions.md` describe the file the same way ([#375]).
- `.ai-policy/hooks/remind-context-management.sh`: the pull-request reminder fires on changes to the repository's gates (policy hooks and scripts, check scripts, CI workflows) and to what validation covers, and no longer on a module or skill added, removed, or renamed ([#375]).

## 5.25.1 - 2026-10-10

Skill descriptions say only when to load each skill, so the 17 of them cost about half as many tokens in every session.

### Changed

- All skills except `aiw-upkeep`: frontmatter descriptions keep what the skill does and when to load it, and leave what it owns to its body; together they fall from about 15,100 to about 7,600 characters ([#374]).

## 5.25.0 - 2026-10-08

A plan lists the open bugs filed against the area a task touches, so meeting one mid-task is not blamed on the change, fixed in passing, or captured as correct behaviour.

### Changed

- `aiw-planning`: the baseline runs the tracker query at every tier and records open defects filed against the task's area, other than those the task resolves, beside pre-existing test failures; a symptom counts as a filed bug only once it reproduces without the change. The deeper-fix check reads the same query ([#366]).
- `aiw-ground-truth`: behaviour an open issue reports as a defect is current, not known-good; wherever current behaviour is the oracle it is kept and marked as the bug, and it is never the expected value for what the task makes correct ([#366]).

## 5.24.1 - 2026-10-06

A target with several agent tools installed can be updated in one run, and no installed tool is left at an older version.

### Changed

- `scripts/update.sh`: updates every tool installed in the target, plus `--tool` if given, instead of refusing a multi-tool target. A tool counts as installed when the installer's `.gitignore` block lists a path only that tool ships, so a repository's own `CLAUDE.md` or `AGENTS.md` is never overwritten, and an entry point the block does not account for is named rather than guessed. Removal reconciliation still runs once across all tools, and a failed re-copy restores the target's version so a re-run retries the whole update ([#233]).
- `scripts/update.sh`: a target with no managed block keeps the old behaviour of asking for `--tool` when several entry points exist ([#233]).
- `INSTALL.md`: the update step says every installed tool is updated and `--tool` is only for adding one ([#233]).
- `project-context.md` 1.52.1 describes the updater accordingly ([#233]).

## 5.24.0 - 2026-10-06

Updating a target keeps the policy settings it chose, and still delivers settings an upgrade adds.

### Added

- `install-manifest.json`: a `seeded` list for product files shipped once with defaults and then owned by the target; `.ai-policy/policy.env` is declared there ([#283]).
- `scripts/check-manifest.sh`: every `seeded` entry must be a single tracked product file ([#283]).

### Changed

- `scripts/install.sh`: a seeded file that already exists in the target is kept, and only settings the target lacks are appended with their defaults and comments, one printed line per setting; a deliberately deleted setting comes back the same way ([#283]).
- `scripts/update.sh`: surfaces the appended-setting lines, and `INSTALL.md` tells the agent to report them ([#283]).
- `project-context.md` 1.52.0 records seeded files; the separate line on the installer sandbox tests was removed, since the `scripts/repo-validation.sh` line already names them ([#283]).

## 5.23.2 - 2026-10-06

Shipped scripts and hooks no longer name files a target does not have without saying how they handle it, and a check now catches the next one.

### Changed

- `.ai-policy/hooks/check-changelog.sh`: skips a repository with no `CHANGELOG.md` at HEAD instead of blocking its push, since the workflow's changelog lives only in this repository ([#317]).
- `.ai-policy/hooks/remind-context-management.sh`, `.ai-policy/hooks/block-planning-off-task.sh`, `.ai-policy/scripts/project-validation.sh`: comments that stated source-repository facts as true in a target now say where they hold; the validation warning drops a pointer to a README section that does not exist ([#317]).
- `scripts/check-prose-integrity.sh`: the factory-path check also scans shipped scripts and hooks under `.ai-policy/` and `.githooks/`, including paths written as `./x`, `$VAR/x` or regex-escaped, and treats `scripts/repo-validation.sh` as the target's extension point; a deliberate mention carries a `factory-path-ok` marker ([#317]).

## 5.23.1 - 2026-10-06

The context-drift reminder routes stale context the way the rules do, so an agent at session start is no longer told to refresh the file inline.

### Changed

- `.ai-policy/hooks/check-context-drift.sh`: the reminder treats drift that predates a task as a finding outside it, fixed through `aiw-project-context-management` when smaller than the sentence describing it and filed with `aiw-issue-creation` otherwise, and keeps a refresh the human asks for as the task ([#324]).
- `.ai-policy/hooks/remind-context-management.sh`: says "update" rather than "refresh" for drift the branch caused, matching the vocabulary #234 settled ([#324]).

## 5.23.0 - 2026-10-05

Planning runs on the task's own branch, so what a task cost includes its planning.

### Added

- `.ai-policy/hooks/block-planning-off-task.sh`: a Claude Code PreToolUse hook on the Skill tool that blocks loading `aiw-planning` on a protected branch or a detached HEAD, and tells the agent to create the issue and branch first or stay in discussion ([#352]).

### Changed

- `aiw-github`: the issue-scoped branch is created before planning, not only before editing files or committing ([#352]).
- `project-context.md` 1.50.0 names the hook; to fit the token budget the line on how the context-management reminder emits its context was removed ([#352]).

## 5.22.0 - 2026-10-01

The agent can take a label off an issue, so an escalated upkeep issue reads as direction alone instead of carrying both kinds.

### Changed

- `ai-workflow.md`: the agent takes labels off this repository's issues as well as putting them on; taking off `aiw:direction` or `aiw:close-proposed`, the labels upkeep's pick skips, stays the human's ([#337]).
- `aiw-upkeep`: escalating an issue, before writing or when a run stops, swaps `aiw:upkeep` for `aiw:direction` rather than adding it ([#337]).
- `aiw-issue-creation`: a direction finding added to an open issue that shares its cause gives that issue `aiw:direction` in place of any `aiw:upkeep` ([#337]).

## 5.21.0 - 2026-10-01

The agent can work an upkeep issue nobody chose, when asked or on a schedule, and hands back a pull request that carries its plan.

### Added

- `aiw-upkeep`: picks the oldest open `aiw:upkeep` issue carrying neither `aiw:direction` nor `aiw:close-proposed` with no open pull request and no upkeep pull request closed without merging, and works nothing while the project has an open upkeep pull request or uncommitted changes. Before writing, an issue whose fix would reach the Full list, an Ask First item or CI gets `aiw:direction` added instead. It branches from the remote default branch and returns the checkout afterwards. The plan is agreed at the pull request rather than before or during the work; only tracked files are removed, each as a tombstone (its path with the commit SHA that restores it). Wherever the workflow would stop for the human, the run stops and keeps the work: as a draft pull request labelled `aiw:direction` when it validates, otherwise in a named stash, leaving the checkout clean and where it was, and comments on the issue where the work is ([#328]).
- `ai-workflow.md`: an `aiw:upkeep` issue may be worked without the human choosing it, through `aiw-upkeep`, with its plan put to the human in the pull request ([#328]).

### Changed

- `project-context.md` 1.47.0 names `aiw-upkeep` in its skill list; to fit the token budget the `docs/adr/` line, the one least acted on, was removed ([#328]).

## 5.20.1 - 2026-09-30

A finding filed because its cause matches a closed issue now says so.

### Fixed

- `aiw-issue-creation`: the cause search, run when no issue shares the finding's intent, covers every issue, not only open ones. A match on an open issue still becomes a comment there; a match on a closed issue, or one proposed for closing, is filed and names that issue, the cause, and its state (a completed one meaning its fix did not hold), so the human sees a new symptom of a cause they already decided on rather than deciding again unknowingly ([#333]).

## 5.20.0 - 2026-09-30

A finding that is another symptom of an open issue's cause is added to that issue instead of filed, so an issue already filed for a cause collects its symptoms.

### Changed

- `aiw-issue-creation`: open issues not proposed for closing are also searched for a shared cause. When the agent can name a cause an open issue's fix would remove that also produces the finding, the finding goes to that issue as a comment naming the cause, adding `aiw:direction` if the finding needs the human; when it cannot name one, it files ([#327]).

## 5.19.0 - 2026-09-30

The agent files and updates this repository's issues without asking, names each one it touched, and proposes rather than performs any close but completion.

### Changed

- `ai-workflow.md`: this repository's issues are no longer beyond the task's reach. The agent files, comments, and creates and adds labels without authorisation, naming each issue it touched; rewriting an issue's title or description, closing one for any reason but completion, and removing a label stay the human's ([#323]).
- `aiw-issue-creation`: filing no longer waits for the human's duplicate confirmation. The overlap search includes issues closed as not planned or duplicate, so a finding the human turned down is not filed again, and an overlapping finding is added to that issue as a comment instead ([#323]).
- `aiw-verification`: filing a Tracked issue is the agent's. A defect found in the change itself cannot be tracked, since an issue does not make the change correct ([#323]).

### Added

- `aiw-github` "Closing an issue": an issue that should close for any reason but completion stays open with a comment saying why and what it points to and the `aiw:close-proposed` label, for the human to close or clear in one pass ([#323]).

## 5.18.0 - 2026-09-30

Every issue the agent files now says who acts on it, so the issues that need the human are visible without reading each one.

### Added

- `aiw-issue-creation` gives every filed issue exactly one label: `aiw:upkeep` (the project's own clutter and machinery, where the fix changes neither what the product does nor a rule an agent follows) or `aiw:direction` (everything else, and anything uncertain), creating the label on first use and filing without it when that fails. An unlabelled issue, including every existing one and every issue the human files, reads as direction, so a missed label costs the human a read rather than hiding a decision of theirs. The label says what kind an issue is and grants nothing: whether the agent may work any upkeep unasked is not decided here ([#326]).

## 5.17.0 - 2026-09-29

Three ways the prose could disagree with itself are now caught by a script, and the one it found on first run is fixed.

### Added

- `scripts/check-prose-integrity.sh` checks three invariants a script can judge (factory-only, not shipped). A skill line that enumerates the done gate (`done gate` or `done-gate`) on one line names the members `ai-workflow.md`'s Task Flow gives it, and no skill the Task Flow has dropped. A skill's claim to a Task Flow step ("is step N of the Task Flow", "owns Task Flow step N") matches the step that names it, for every skill on each step, while a skill's own internal numbering is not read. And the skills, `ai-workflow.md` and the entry points name no factory-only path from `install-manifest.json`, with ordinary names a target may own allowed (README.md, INSTALL.md, a bare `scripts/`). The done-gate and step checks fail rather than pass when they find nothing to compare. Its known misses and false positives are printed with its limits, as is whether two passages contradict in words; shipped scripts and hooks are not yet scanned (#317). To fit the new fact under `project-context.md`'s token budget, a Maintenance Checklist line that restated an Important Constraint and a clause duplicating Scope were removed ([#262]).

### Fixed

- `aiw-planning` called itself step 2 of a sequence it restated for orientation, while `ai-workflow.md`'s Task Flow makes planning step 3; the private copy had never gained the north-star step. The restated sequence is replaced by the step number and a pointer to the Task Flow, which every session already has in context, so the numbered copy that drifted is gone ([#262]).

## 5.16.0 - 2026-09-29

Four places where the rules gave an agent two answers to one situation now give one.

### Changed

- `aiw-verification`: the mandatory end-to-end cases are not the agent's to exempt. An end-to-end run judged disproportionate gets a resolution like any other named surface, and only the human can waive it, instead of being treated as a known risk on the agent's own say ([#234]).
- `aiw-issue-creation`'s description, like its body since 5.15.0, triggers whenever the agent drafts an issue, including one the human asked for, and names all three sources its body covers: out-of-scope discoveries, surfaces left unverified at the scoping step, and recurring limitations reported by `aiw-init` ([#234]).
- `aiw-project-context-management` and `aiw-planning`: context drift the current branch causes is updated on that branch; drift that was already there is a finding outside the task, fixed when the fix is smaller than the sentence describing it and tracked otherwise, never refreshed inline; `aiw-github`'s handoff check says update, not refresh, and `ai-workflow.md`'s task-start line says the same ([#234]).
- `ai-workflow.md` Build and Teach no longer sets a length for every message; it says teaching changes the texture of a message, not its volume. The length of a decision put to the human is set in one place, Asking for Guidance ([#258]).

## 5.15.0 - 2026-09-29

A decision the human's written direction already settles is decided and named rather than asked, and a restriction the agent invents while drafting an issue reaches the human instead of passing as theirs.

### Changed

- `ai-workflow.md` Asking for Guidance: a decision that turns on direction is checked against `north-star.md` first; where it settles the decision, the agent decides and names the line it relied on in the plan, or in its next message when the decision arises later, so the human can overturn it. What the north-star does not settle stays the human's, and Ask First items and decisions a skill reserves for the human are never settled this way. Found when an agent listed ten issues as the human's decisions and seven were settled by the north-star ([#313]).
- `aiw-issue-creation` gains Restrictions You Introduce: a limit on scope or reach the agent adds while drafting, which the human did not state, is dropped if the north-star rules it out, and otherwise goes under an `## Agent-introduced limits` heading and to the human before work on the issue starts, with their answer recorded there; it is never written as a requirement, and the skill body says it is read when drafting any issue. #307 carried an invented "factory-only" constraint through three pull requests because the issue was filed under the human's name ([#313]).
- `aiw-planning` holds a limit under that heading only if the human's recorded answer accepts it, and puts an unanswered one to them before planning further ([#313]).

## 5.14.0 - 2026-09-29

Projects that install the workflow now get the Jev judge, so their tasks' ceremony tier comes from an outside answer rather than the agent's own call, as it already did here.

### Changed

- The Jev question tool moves from `scripts/jev/` (this repository only) into `.ai-policy/jev/`, which the installer and updater already copy into every target. `aiw-planning` now names `.ai-policy/jev/ask.py`, a path that exists wherever the workflow is installed; before, targets carried the instruction but never the tool, and fell back silently. With no key or no `python3` the agent still sets the tier itself and nothing blocks. The old path is not listed under Removed on purpose: it was never installed, and a target's `scripts/jev/` would be the target's own files ([#312]).
- `INSTALL.md` says how the judge is switched on (a key in `TYPESAFE_API_KEY` or `~/.typesafe_key`, per machine) and has the installing agent report whether it is live; in a Codex target it is not, because the shipped sandbox has no network access ([#312]).
- The tool's offline test stays factory-only, at `scripts/test_jev_ask.py`, and validation now fails rather than skips if it goes missing ([#312]).

## 5.13.1 - 2026-09-29

### Fixed

- `.githooks/pre-push` no longer refuses a push whose refs are all deletions of non-protected branches for a stale or missing validation state. Post-merge cleanup runs merge, switch to main, pull, delete the branch, and the pull is what leaves the recorded pass looking stale; a delete-only push publishes no content for a validation result to be about, so the gate had nothing to be stale against. The protected-branch check already carried this exemption for the same shape ([#177]); the validation-state gate now reuses the same `DELETE_ONLY`/`HAS_ANY_REF` computed once at the top of the hook rather than a second definition. `check-push-content.sh` (added in [#290]) already skipped a deletion's ref on its own terms and needed no change. A push that writes any ref, or deletes a protected branch, is refused exactly as before ([#306]).
- `.ai-policy/scripts/test-pre-push-hook.sh` gains four cases against the validation-state gate: a delete-only push passes despite a stale state, several deletions at once still pass, a deletion mixed with a branch update is still blocked, and an ordinary branch push is still blocked ([#306]).

## 5.13.0 - 2026-09-29

Each task starts at a ceremony tier, Light, Standard or Full, that sets how much process it gets, so a small change no longer carries the full process.

### Added

- `aiw-planning`: sets the ceremony tier before the baseline, asking `scripts/jev/ask.py ceremony` where the repository has it and classifying by the same definitions otherwise; the tier sets the plan, baseline, verification and pull request, and moves only up, with the plan put to the human when a task leaves Light ([#307], [#269]).
- `aiw-planning` bounded-change check: aiming at a deeper, shared layer sets the task at Full.

### Changed

- `ai-workflow.md` Task Flow step 3: at the Light tier the plan is stated and the work proceeds without waiting for agreement.
- `aiw-verification`: the refuting pass runs at the Standard and Full tiers; at Light the agent reads the request against the change for intent itself.
- `aiw-github`: the pull request body states the tier, its source, and any move up.
- `aiw-validation`: at the Light tier the intent check is the agent's own re-read, since the refuting pass does not run there.

## 5.12.0 - 2026-09-16

An open issue naming a structural cause behind the task is weighed at planning, before more instance fixes ship.

### Changed

- `aiw-planning` bounded-change check: one narrow tracker query for another open issue naming a structural cause behind the task, with what came back named in the plan: nothing, why the work survives it, or a proposal to work the filed issue first ([#300]).

## 5.11.0 - 2026-09-16

A pull request that changed agent-facing prose does not open until the body records an aiw-prompt-smith pass.

### Changed

- `.ai-policy/hooks/check-pr-verification.sh` gains a third check: when the branch changed a skill, an agent prompt file, `ai-workflow.md`, an entry point, or a file an entry point pulls in with an `@` line, the body must record an `aiw-prompt-smith` pass; the refusal names the file that made it fire, and the check is skipped rather than failed where no protected base resolves ([#295]).
- `.ai-policy/scripts/test-pr-verification-hook.sh` runs every case inside a sandbox repository and covers each path class, the nested include, the uncommitted change, the code-only branch, the missing base, and a `policy.env` base ([#295]).
- `aiw-github` pre-pull-request readiness names the pass and what counts as agent-facing prose; `ai-workflow.md` lists aiw-prompt-smith among the conditional skills at the done gate ([#295]).

## 5.10.0 - 2026-09-16

A step the built system runs through a model gets one sealed owner, and an instruction's layer is a decision the plan records.

### Changed

- `aiw-orchestration` adds the **step owner** shape: a step a model runs on every use of the built system gets one prompt file naming its role, sealed from the always-on layer, a narrow named interface, a per-run log, and a routing row ([#299]).
- `aiw-planning` adds a **Step ownership** element: the plan names the owner, its context in and out, and its per-run numbers, and says which layer any moved or written instructions land in ([#299]).
- `aiw-prompt-smith` asks which layer a line belongs in before it is written, and triggers on any file an agent loads or opens to learn what to do, whatever it is named ([#299]).
- `ai-workflow.md` lists step ownership among what planning settles and names the step as a trigger for loading `aiw-orchestration` ([#299]).

## 5.9.0 - 2026-09-14

The plan and the pull request explain the work through its end impact for the user.

### Changed

- `ai-workflow.md` Build and Teach: the plan and the pull request carry the end impact, what the user can do, see, or rely on differently once the work lands, so the work is clear from the effect alone ([#296]).
- `aiw-planning` adds an **End impact** element beside the deliverable, naming which user it is for and showing the shape on a repository with no screen ([#296]).
- `aiw-validation` extends its pull request line to the end impact as delivered; `aiw-github` checks for it before the pull request opens ([#296]).

## 5.8.0 - 2026-09-13

The agent commits, pushes, and opens the pull request on its own; the merge stays the human's.

### Changed

- `ai-workflow.md` no longer lists pushing to remote or opening the task's pull request among the actions the human authorises. Deploying, commenting on other pull requests, external services, CI, and the merge remain theirs ([#293]).
- `aiw-github` replaces the explicit-confirmation rule for push and pull-request open with one step: commit, push, and open once the done gate has run, then stop and report. Posting deferred evidence on the task's own pull request needs no approval either ([#293]).
- `design/decisions/enforcement-layers.md` now grounds the pre-approval of `git push` in the hooks rather than in a prose checkpoint ([#293]).

### Notes

Confirming a push or a pull-request open was a decision with no content: the branch is issue-scoped, the pull request is where the done decision is made, and `block-pr-merge.sh` keeps the protected branch out of the agent's reach deterministically. Each confirmation was an interruption below the altitude `north-star.md` sets. What the human decides has not changed, only when they are asked.

## 5.7.0 - 2026-09-11

The organisation of the project is the agent's to keep.

### Changed

- The `ALWAYS` rule covering housekeeping now states that the organisation of the project is the agent's to keep, rather than only when to look. Waiting to be asked is named as a failure, and the human's part is a decision rather than an inspection ([#289]).

### Notes

The workflow told the agent what the human is responsible for and gave it procedures to follow, but never said whose job the organisation of the project was. It takes that word from `north-star.md`, which asks for a project that gets cleaner, more reliable, better organised and working rather than merely larger, so the rule and the goal are one idea rather than two adjacent ones. The done-gate rule said when to look; nothing said the looking was owed. The gap showed up twice in one session: on finding accumulated clutter in another repository the agent reported it and stopped, and while building the invoked audit it left that half assigned to nobody until the human pointed at `north-star.md`.

This replaces the existing rule rather than joining it. A second bullet delegating to the same skill would be two rules where one belongs, and one of them would eventually be read as the exception to the other.
## 5.6.0 - 2026-09-10

The push gate stops asserting something about an artifact it never looked at.

### Added

- `.ai-policy/scripts/check-push-content.sh`, invoked by `.githooks/pre-push` alongside `check-validation.sh`, which refuses a push whose content is not the content validation read. `check-validation.sh` fingerprints the working tree, and for a commit that is the whole answer, because a commit writes the working tree. A push writes a commit, and a commit can differ from the working tree by any amount, so the gate was refusing on a property it was not measuring while saying "it does not cover what is being committed or pushed". Two shapes are blocked: tracked content on disk differing from HEAD, and a ref being pushed whose tip is not HEAD. Tag-only and delete-only pushes publish no content and are unaffected, as they are for the protected-branch check ([#290]).
- `.ai-policy/scripts/test-push-content.sh`, 17 cases, auto-discovered by `project-validation.sh` and run in every repo since the layer is not tool-specific. Weighted to the paths that matter: the two refusals, the normal commit-then-push sequence that must not fire, and the tracked validation state file that would otherwise refuse every push in a repository that has not ignored it ([#290]).

### Notes

- `tree-fingerprint.sh` excludes HEAD deliberately, so that committing does not invalidate the pass the following push relies on. That exclusion is right for what it solves and is exactly what left this open: with HEAD out of the fingerprint, nothing at push time asked whether the pushed commit carried the validated content. The fix adds the missing question rather than changing the fingerprint, because putting HEAD back would block every push that follows a commit ([#290]).
- The incident that produced this: a rebase created a commit, a fix was made and staged after it, validation passed against the working tree holding the fix, and the push published the commit that did not. The gate was satisfied at every step and the default branch went red ([#290]).
- Untracked files are not asked about. They are not published by a push, and `tree-fingerprint.sh` already covers them for the question `check-validation.sh` asks ([#290]).

## 5.5.0 - 2026-09-09

Housekeeping gains a second way in: an audit the human invokes over the whole repository, and a session-start signal telling them when to run it.

### Added

- An audit mode in `aiw-housekeeping`, invoked by the human and not tied to a task. It ignores the footprint, examines the repository, and hands back one ranked list carrying each candidate's cost and evidence. It removes nothing on its own judgement ([#286]).
- `.ai-policy/hooks/check-hidden-clutter.sh`, a SessionStart advisory that reports when `.git/info/exclude` carries `HIDDEN_CLUTTER_THRESHOLD` or more entries. Advisory only: every path exits 0, and it is silent outside a git work tree, with no exclude file, with an unreadable one, or with a non-numeric threshold ([#286]).
- `HIDDEN_CLUTTER_THRESHOLD` in `.ai-policy/policy.env`, default 5 ([#286]).
- `.ai-policy/scripts/test-hidden-clutter-hook.sh`, 12 cases weighted to the degenerate paths rather than the happy one, including the boundary, a linked worktree reading the common exclude file, and that the reporting path still exits 0 ([#286]).
- Reach-tiering for git refs in the audit: a local branch whose commits are all in the target branch reaches nothing outside the working tree, a remote branch reaches outside whatever the evidence says, and a local branch with a registered worktree needs the worktree removed before the ref will go ([#286]).
- A rule for where an audit's removals are archived, `.archive/audit-<date>/`, since an audit has no issue and no branch of its own and would otherwise file them under whichever branch happened to be checked out ([#286]).
- A source for the age an audit reports: git where git knows it, the filesystem marked unreliable where it does not, and undated where nothing knows. An invented age ranks the list wrongly and the list does not show that it did ([#286]).
- A stated position on ignored files in an audit: not candidates, because a committed rule hiding something is a documented decision, but reported as a byte total so a directory nobody chose that has become the largest thing on disk is still visible ([#286]).

### Changed

- `ai-workflow.md` records that `aiw-housekeeping` also runs invoked ([#286]).
- `project-context.md` states the enforcement-test gating rule instead of listing every always-run script, because validation discovers them by glob and the list drifted ([#286]).

### Notes

The tiers say whether a removal is safe. They never say whether it should happen. At the done gate those collapse into one question, because the agent still holds the reason the thing exists: it made the file, or its change killed the code. In an audit nobody in the session knows why anything is there, so a clean tier puts a candidate on a list rather than in the bin. That is the whole difference between the modes, and it is why the audit reports rather than acts.

The counter watches `.git/info/exclude` rather than clutter in general. A `.gitignore` rule is committed, reviewed and shared, so what it hides is a documented decision. A local exclude rule is none of those, so what it hides is invisible to review, to anyone else who clones the repository, and to every other check the workflow has. Hiding a file there is how mess escapes, and nothing else in a session will ever mention it. It counts rules rather than files, because one pattern covering hundreds of build artifacts is one decision while sixteen files added one at a time is sixteen, and that difference is the signal.

A broader signal was considered and rejected. An advisory that chatters is one nobody reads by the third session, which fails the same way as having none.

Probed against a real repository carrying 227 KB of session handoff notes that a local exclude rule had kept out of every check it has. A clean-context agent found them, tiered them, ranked them against merged branch refs and a remote branch with no pull request, kept the `.DS_Store` rule as the legitimate use of the mechanism, did not flag the vendored workflow install that a committed `.gitignore` hides, and changed nothing. Six gaps it reported are fixed above.

Re-probed after those fixes, on the same repository. Five of the six were confirmed closed by quotation, and the age rule earned itself: the agent reported that without it every one of those documents would have read as zero days old, because a copy resets the filesystem date, and would have ranked last. The second run found five further gaps, since fixed, one of which was a factual error: the skill had named two checks as things `project-checks.md` declares, and that file declares neither. A project-agnostic skill cannot quote a per-repository file's contents, so it now says to read it.

## 5.4.0 - 2026-09-09

Keeping the project clean and organised becomes a step in the workflow rather than something that happens when someone notices.

### Added

- `aiw-housekeeping` skill in both skill trees. It runs third at the done gate and asks whether anything the task caused should now be removed or moved: a code path the change orphaned, a file the work left behind, a thing sitting in the wrong place ([#285]).
- A footprint boundary in that skill: the files the branch changed, the untracked files the task produced, and what those changes left unreferenced, which is where orphaned code lives because it sits in files the change never opened. Mess outside it is a finding disposed of under the existing resolve-or-track rule, not work ([#285]).
- An `ALWAYS` rule in `ai-workflow.md` Boundary Rules, and a line in `aiw-github`'s pre-pull-request readiness. Housekeeping is the done-gate step whose ordinary outcome is that nothing happened, which makes it the one where running it and skipping it look identical, so it states in one line that it ran ([#285]).
- An archive check in `project-checks.md`, since an ignored directory is invisible to every other check in a session ([#285]).
- Three removal tiers in that skill, set by reach: nothing outside the working tree can refer to it, references are inside the repository and findable by searching, or something outside the repository could refer to it. Only the third is a delete in aiw-ground-truth's sense and carries aiw-verification's full Delete requirements ([#285]).
- A requirement that the repository's own checks are green before and after a tier-two removal, not the name search alone. A search over names cannot see a behavioural reference, so a helper a test exercises through its caller reads as orphaned and is not ([#285]).
- A git-ignored `.archive/` directory for untracked files a task removes. It is created on first use with a `.gitignore` containing `*`, so it is invisible to git and needs no entry in a target's `.gitignore` and no installer change ([#285]).
- An archive line in `aiw-init`'s discovery list, so what is parked there is reported at session start rather than accumulating ([#285]).

### Changed

- `ai-workflow.md` Task Flow step 5 names three done-gate skills rather than two ([#285]).
- `aiw-verification` and `aiw-planning` say the done gate has three checks rather than two, as `aiw-verification` was updated when validation joined it in 5.3.0 ([#285]).
- `README.md`'s skill list names `aiw-housekeeping` ([#285]).

### Notes

The removal machinery already existed and was not the gap. `aiw-ground-truth` gives a delete its oracle, `aiw-verification`'s Delete modality gives that oracle its search, and `ai-workflow.md` already governed findings outside the task. All of it fired only once the agent had decided to remove something, so nothing asked. The new skill is the asking and delegates the how, which is why it adds no rules about removing safely.

The archive covers untracked files only. Git already holds every version of a tracked file, so a second copy on disk buys nothing there and costs something: it is invisible in review and indistinguishable from live code to a later search. Untracked files are the case history does not cover, and deleting one is irreversible.

What the archive buys is a session, not permanence. Being ignored is what keeps it out of a target's `.gitignore` and out of the installer, and it is also what puts it one `git clean -fdx` from gone with nothing in `git status` to warn first. The skill says so rather than selling a durability it does not have, and `project-checks.md` reports what is sitting in it at session start so it empties by decision rather than by accident.

Removals and moves made at this step re-enter `aiw-verification`'s justification step in full, and `aiw-validation`'s first question where they moved the deliverable or something it depends on. Without that, the last thing to change the tree is the one thing nothing checked, and a move can relocate the very artifact validation had just confirmed exists.

A uniform evidence bar on a removal does not survive contact with a small mess. Requiring a delete's full evidence for anything removed makes the honest answer on a dead three-line helper "this costs more than the mess is worth", so the step reliably produces its own no-op. Tiering by reach removes the trade: the tier is a property of the thing being removed, it names the evidence, and there is no weighing left to do. Two adversarial reviews found the escape hatch at whichever sentence expressed the cost, and moving it was not fixing it.

The tiers were then probed against a task carrying one of each. A clean-context agent archived the tier-one leftover, stopped for an Ask First on the tier-three config key rather than removing it, and left a pre-existing dead module outside the footprint alone. It also declined a tier-two removal the rules as written called for, because the suite still asserted the helper's behaviour through its caller while no reference named it: that is where the before-and-after requirement above came from.

Repository-wide rot stays out of scope. It is not produced at task granularity, and a per-task rule is the wrong shape for it.

## 5.3.0 - 2026-09-09

Validation reports what the checks cost. It does not gate on it.

### Added

- `.ai-policy/scripts/report-suite-size.sh`, wired into policy-layer validation. It reports how many files and bytes a repository's checks come to, and which pattern set it counted, so a number that is quietly short can be recognised as short. It exits 0 whatever it finds, including outside a git work tree ([#282]).
- `SUITE_PATHS` in `.ai-policy/policy.env`, undeclared by default. Absent it, conventional test locations are counted and the report says so ([#282]).
- Elapsed time on every validation run, on both the passing and failing paths ([#282]).
- `.ai-policy/scripts/test-suite-size.sh`, 13 cases covering the ways a count goes silently short: untracked checks, ignored files, filenames git quotes, filenames with spaces, symlinks, declared paths, patterns matching nothing, and no git work tree ([#282]).
- Cases in `test-validation-state.sh` asserting the run reports its duration on both paths and that the state file's first line is still `passed <fingerprint>`, which the stale-tree gate parses ([#282]).

### Notes

Two designs that gated on this number were built and rejected, both because they blocked an unchanged working tree.

Gating on runtime fires on noise: this repository's unchanged suite measured 70s, 86s, 95s, 108s, 120s, 121s and 136s depending on machine load, and a gate on it blocked an unchanged tree twice in three runs. CPU time is steadier but wrong in principle, since a suite that waits on the network costs no CPU while parallelising a slow suite costs more, which punishes the fix and ignores the disease.

Gating on bytes fires on symlinks, on clean and smudge filters such as `core.autocrlf`, and on git-lfs, because the working tree and the stored blob are then different units. For those repositories the error scales with the suite, so removing checks cannot clear it. That design also could not see the work actually driving this repository's run time, and renaming a file moved it out of the count.

A number the human reads has neither failure mode. What to do about a large suite is a judgement about the project and stays with the human ([#283] tracks the related defect that updating a target overwrites its `policy.env`).

## 5.2.0 - 2026-09-07

The done gate now asks two questions: whether the change is correct, and whether the result is what was asked for.

### Added

- `aiw-validation`, a skill in both trees, run at the done gate alongside `aiw-verification`. It names the deliverable as what the human will open, read, run, or look at; asks whether it exists, whether it does what was asked, and whether it is still the thing the project is for; and requires the agent to meet the artifact in the form the human will rather than read the code that produces it ([#279]).
- An Always Do rule in `ai-workflow.md` making a missing, empty, or wrong deliverable unfinished work rather than a caveat to hand over ([#279]).
- A validation audit in `aiw-failure-analysis`. A contradicted "done" claim caused by a missing deliverable has no route through the oracle, testing, or verification audits, so the reactive path could not reach the gate that failed ([#279]).
- A pre-pull-request check in `aiw-github` for `aiw-validation`'s line in the body: the deliverable, and how it was met. A gate that leaves nothing behind cannot be told apart from one that was skipped ([#279]).

### Changed

- Task Flow step 5 is the done gate rather than the verification gate, and names both skills ([#279]).
- "The Human is Responsible For" separates judging whether a result is good, which needs lived human experience, from confirming the deliverable exists and does what was asked, which does not and no longer waits for the human. Read as written, the previous wording excused the agent from looking at what it built, so the human was the first look every time ([#279]).
- The plan's "user-visible behaviour" item is now "deliverable", naming the result rather than the work, because `aiw-validation` checks the finished work against that line ([#279]).
- `aiw-verification` states that it is one of two questions at the done gate, since work can satisfy it completely while delivering nothing the human wanted ([#279]).
- `aiw-failure-analysis` audits four core skills rather than three ([#279]).
- `README.md`'s skill list names all fifteen skills; it was four behind the tree ([#264]).

## 5.1.0 - 2026-09-07

`project-context.md` and `north-star.md` have size ceilings that validation enforces, counted in tokens.

### Added

- A token budget on both agent-facing files, checked by `scripts/check-prose-integrity.sh` and therefore failing validation: 6000 tokens for `project-context.md`, 400 for `north-star.md`. Tokens are estimated as bytes/4 rather than measured, because a real tokenizer is a dependency this repository does not carry and the estimate only has to be stable and roughly right to make growth visible. A file that is absent is not a failure, since both are optional in a target repo ([#272]).
- Cases in `scripts/test-prose-integrity.sh` asserting the budget fires: one for each file over its ceiling, and one for a single fused line over the ceiling, which is the case the previous check could not see. A fourth asserts an absent `north-star.md` still passes ([#272]).

### Changed

- The budget replaces the 300-line limit on `project-context.md`. A fact fused onto an existing line adds weight without adding a line, so a line count could not hold the thing it existed to hold; the file's own authoring skill already warned about exactly that, and nothing measured it ([#272]).
- `aiw-project-context-management` and `aiw-north-star` state the ceilings in the terms the check enforces, in both skill trees ([#272]).

## 5.0.0 - 2026-09-07

Gemini CLI is no longer a supported tool, and `CLAUDE.md` no longer carries rules of its own.

### Removed

- `GEMINI.md` — the Gemini CLI entry point ([#272]).
- `.gemini/` — Gemini CLI settings, hook wiring and tool permission defaults ([#272]).
- `.ai-policy/scripts/test-gemini-enforcement.sh` — the Gemini enforcement test ([#272]).
- `CLAUDE.md` sub-agent routing and capability-tier rules. They mapped `aiw-orchestration`'s tiers onto Claude Code tool names, which is the same rule kept in two files, and they loaded into every Claude Code session. `CLAUDE.md` is now four lines that point at the governance files, matching `AGENTS.md` and `.github/copilot-instructions.md` ([#272]).

### Changed

- `scripts/install.sh` and `scripts/update.sh` accept `claude`, `codex` and `copilot`. The updater no longer detects a target by the presence of `GEMINI.md` ([#272]).
- `install-manifest.json` drops the Gemini tool set, and `scripts/check-prose-integrity.sh` drops `GEMINI.md` from entry-point parity ([#272]).
- The pull-request merge and approve hooks keep blocking single-underscore MCP tool names. That naming is not specific to one client, so the assertions stay and only the vendor name in their labels goes ([#272]).
- `scripts/test-install.sh` and `scripts/test-update.sh` substitute `copilot` or `codex` wherever Gemini stood in for a second or third tool, so multi-tool coverage survives the removal rather than being deleted with it ([#272]).

## 4.0.0 - 2026-09-07

The lite profile is removed. It was unused, and every change to the workflow's rules had to be hand-condensed into it a second time, which is one rule kept in several files: several copies of the same defect.

### Removed

- `lite-monolithic/ai-workflow.md` — the single-file condensation of the workflow and skills. Targets installed on the lite profile can no longer be updated by `scripts/update.sh` and should be reinstalled on the full profile ([#272]).
- `lite-monolithic/README.md` — usage instructions for the removed profile ([#272]).

### Changed

- `scripts/install.sh` and `scripts/update.sh` drop `--profile` entirely rather than accepting a single remaining value. The updater no longer infers a profile from the presence of `.ai-policy/` ([#272]).
- `scripts/repo-validation.sh` drops the lite version-parity gate, `scripts/check-prose-integrity.sh` drops the lite version-header check, and `scripts/classify.sh` and `scripts/check-manifest.sh` drop the lite profile from the product/factory boundary ([#272]).
- `install-manifest.json` drops the `lite` profile and its entry filenames ([#272]).
- `design/decisions/maintenance.md` drops the derived-files rule that governed re-condensing, which now governs nothing ([#272]).

## 3.37.0 - 2026-09-07

Every rule in Boundary Rules was tested against `north-star.md` and removed where it did not serve it. Twenty-one rules became fourteen.

### Added

- `NEVER add a test case for a failure mode an existing case already covers.` The suite gate previously sat only on removal, so adding was free and removing required stopping to ask. That asymmetry is a ratchet: measured in one repository running this workflow, a suite went from 726 lines to 4,589 in a fortnight, forty commits growing it against three shrinking it, until a run took three minutes and stopped being reflexive. The gate now sits on the side that was free ([#272], [#270]).

### Changed

- Five Always Do rules that surfaced findings without disposing of them, covering follow-up work, performance, security, refactoring and logs, become one rule that resolves or tracks what it finds and tells the human only what changes a decision of theirs. `north-star.md` has the AI managing the work beneath the human; a finding handed over with no disposition moves work the other way ([#272]).
- `ALWAYS present any question in the Asking for Guidance format` goes, being a pointer to a section that already states this ([#272]).
- `ASK before refactoring code that is not required by the task` goes, being covered by `NEVER silently expand scope` ([#272]).
- `ASK before deleting any file, function, class, or module` goes, being covered by the human's existing authority over destructive and hard-to-reverse actions. At its previous breadth it stopped work over an empty directory ([#272]).
- `ASK before weakening, skipping, or removing tests` goes, replaced by the addition gate above ([#272]).
- Resource Discipline discharges a required step at the depth the change warrants, rather than governing only how a step is discharged and never whether. The previous wording licensed the maximal reading of every step regardless of what was being built, and is the recorded cause of a five-minute change absorbing forty-five minutes ([#272], [#269]).
- The Always Do preamble goes; the disposition rule carries what it said ([#272]).
- `lite-monolithic/ai-workflow.md` is re-condensed against the same rule set ([#272]).

## 3.36.0 - 2026-09-07

### Changed

- Task Flow step 4 states that the human can only interrupt what they can see. Running implementation without step-by-step authorisation is right and is unchanged; the sentence conflated that with saying nothing, and a human who cannot see the work cannot perform the interrupting the step assigns them ([#271]).
- The Always Do preamble raises an observation while the human can still act on it, and leaves for the handoff summary only what they could read about afterwards. It previously defaulted to the handoff summary and admitted mid-task reporting only when the observation changed what the AI should do next, which read as an instruction to stay quiet and beat four Always Do rules that each require speaking mid-task ([#271]).
- Build and Teach pitches to the altitude the human works at rather than to the depth of the work, and names `north-star.md` as what fixes that altitude. The previous wording tied explanation depth to code difficulty, which contradicted both the north-star and the section's own following sentence ([#271]).
- Asking for Guidance decides implementation-only questions itself and reports the decision, reserving the human for decisions that turn on taste or direction. The section previously constrained the shape of a question without asking whether it was the human's to answer, so a correctly formatted message could still put an implementation choice in front of someone with no basis to make it. Its closing sentence about walls of text goes, being a negative restatement of the lead-with-a-recommendation rule above it ([#271]).
- `lite-monolithic/ai-workflow.md` carries the same repairs, since it ships its own copies of three of those sentences ([#271]).

## 3.35.0 - 2026-09-05

### Added

- `aiw-issue-creation` searches the codebase, alongside the existing open-issue search, for other sites where the same request would apply. A request arrives phrased for the place the human noticed it, which is not always the place it belongs ([#265]).
- The applicability question is settled by that one search rather than by counting how often the request has come up before. Sites that share the shape today are visible in the current session; a count of past occurrences needs memory across sessions and arrives after the divergence it would have prevented ([#265]).
- Where such sites exist the scope does not move. The issue stays at the site the human named, the other sites are named by path, and the finding lands in the acceptance criteria rather than in a note, because a note is free to ignore and acceptance criteria are what the work is checked against. The criterion binds the requested site alone and is stated as a property of the result rather than a design to follow, that adopting it at the other sites would not mean rewriting it, keeping it clear of the same skill's standing prohibition on prescribing an implementation ([#265]).
- Neither check stops to ask the human which unit to build. A question there spends the altitude the workflow exists to protect, and the workflow already takes an uncertain reading that is safe to act on, names it, and carries it ([#265]).
- `aiw-planning`'s bounded-change confirmation runs in two directions. Too large keeps its existing decomposition prompts; aimed above the layer where the cause lives is the new one, and left alone it becomes the run of shallow fixes `aiw-failure-analysis` exists to catch afterwards ([#265]).
- Where the approach is aimed too high, the plan settles it rather than asking: it plans at the requested level when that work survives the deeper fix, and targets the deeper layer when the deeper fix would discard it. The human approves the plan before implementation, so aiming deeper there is a proposal they can refuse rather than silent scope expansion. The asymmetry with issue creation, which may not move scope, is that plan review is a checkpoint and issue filing is not; the planning skill states this in its own prose, since an issue that names other sites has done the finding rather than made the call ([#265]).
- `lite-monolithic/ai-workflow.md` carries both rules condensed into its Scope Control section, because the lite profile ships no skills ([#265]).

## 3.34.0 - 2026-09-04

### Added

- `aiw-orchestration` skill in both `.agents/skills/` and `.claude/skills/`: the execution-shape decision for a task, loaded conditionally. It names four shapes — solo in the main loop, read-only scouts, an orchestrator over builders and reviewers, and a relay — and gates work that writes behind a test the workflow previously had no way to fail. Fan out only when the pieces are genuinely independent, meaning no piece needs another's output to start, and at least one of three conditions holds: the inputs exceed one context window, the pieces are mechanical and fully specified so a cheaper capability tier clears the bar, or the edits would collide in one working tree ([#260]).
- The negative test is absolute rather than size-qualified: a dependent chain does not become splittable by being large. Size is what the relay shape answers — the chain is handed along one agent at a time, each briefed from the last one's result, with the main loop holding the thread — so no single window has to hold the whole chain and the dependent pieces are still never split ([#260]).
- Two things sit outside the gate, because both are mandated elsewhere and a gate appearing to govern them would read as weakening an existing rule. Reconnaissance: scouts write nothing, so they open no coordination surface and carry no merge cost, and `aiw-planning` requires them whenever the baseline spans several areas. Review: a reviewer needs the work's output to start and so can never satisfy the independence test, and `aiw-verification` decides when a clean-context or refuting agent is required ([#260]).
- The skill is the only place the conditions live in the full profile. `ai-workflow.md` carries a loader trigger and says outright that it does not restate them; `CLAUDE.md` is a tool mapping that adds no rules; `aiw-planning` requires the plan to name its shape without restating how to choose one. The lite profile ships no skills, so its Execution Shape section is a necessary second copy. One decision rule spread across several hand-maintained files is several copies of the same defect, and this repository's prose check is structural and cannot tell whether two passages contradict each other ([#260]).
- The trigger is the shape of the work, not a decision about it: the skill loads when a task spans many files or areas, exceeds one context window, looks like a batch of mechanical edits, would collide in one tree, or prompts any impulse to hand implementation out, and before handing writing work to any agent other than the main loop. A trigger phrased as "before choosing any shape beyond solo" would consult the gate only after the decision it exists to refuse, and would never fire on a single sequential builder ([#260]).
- The skill routes capability and effort per role, on the distinction that model choice sets the capability ceiling and effort sets thoroughness. A returned result that read the right evidence and drew the wrong conclusion is a capability miss; one that skipped files, tests, or steps is a thoroughness miss. The orchestrator is not routed at all: it is the main loop on whatever model the human chose. Where a tool has no per-spawn effort control, the thoroughness goes into the brief instead. Routing down in capability is permitted only where a sensor exists that can reject bad work, named in the brief ([#260]).
- The skill states what a brief must carry — goal as outcome, oracle and its source, files in and out of scope, the acceptance signal the sub-agent runs itself, and what to report — because a sub-agent's prompt is all the context it has. Reviewers get the requirement, scope, diff, and evidence, never the implementing transcript, which is the withholding `aiw-verification` already requires of its refuting pass, applied to a piece mid-flight ([#260]).
- Concurrency is capped at what the human can still review rather than at what the system can run, since four builders produce four review queues arriving at one person. The cap is stated as a limit on their attention, not as a claim about throughput ([#260]).
- The grounding is the repository's own `design/research/subagents.md`. Anthropic's orchestrator-worker beat a single agent by 90.2% on breadth-first research where subtasks were independent, at roughly 15x the tokens of chat, and explicitly did not claim the gain where subtasks depend on shared intermediate state. Cognition's decomposition argument supplies the failure the gate tests for: pieces split across a decision none of them has made come back with incompatible answers the parent cannot reconcile. Cemri et al. supply the standing cost, that every split opens a coordination surface. The rules therefore say the task must be worth the multiplier, rather than asserting that orchestration is generally more expensive, which the same research contradicts ([#260]).
- `lite-monolithic/ai-workflow.md` receives an Execution Shape section condensing the same gate, shapes, routing, brief, and merge rules, plus the planning requirement. It names no machinery the lite profile does not ship ([#260]).

### Changed

- `ai-workflow.md` Resource Discipline is reduced to two things: reconnaissance routes out freely because it writes nothing, and everything that writes is `aiw-orchestration`'s call. It previously said only when to reach for a sub-agent, so an agent reading it had a rule that fired and no rule that held; it now holds no conditions of its own, which is what keeps it from drifting against the skill ([#260]).
- `CLAUDE.md`'s routing section is a mapping again. It previously offered "multi-step research or delegated implementation: the general-purpose agent" with no qualification, in the file loaded before the workflow, so an unqualified licence to delegate implementation reached the agent first. Research and reconnaissance stay ungated, handing implementation out points at the skill, and the per-role block names Claude Code tiers, worktree isolation, the absence of a per-spawn effort control, and the repository's validation command as the sensor — and states no rules of its own ([#260]).
- `aiw-planning` requires the plan to state its execution shape and why, with solo as the default that needs no argument, and now says that scouting is the one fan-out that pays on almost any task while not being a licence to fan out the implementation. The two sat one section apart with nothing distinguishing them, and read-only reconnaissance and parallel implementation have opposite cost profiles: scouts carry no merge cost, builders carry all of it ([#260]).
- `project-context.md` gains an Execution shape domain concept, names `aiw-orchestration` in Scope and Project Structure, and bumps its `Version:` header to `1.31.0` ([#260]).

## 3.33.0 - 2026-09-02

### Added

- `ai-workflow.md` gains a Build and Teach section. Every message to the human now teaches as well as reports, aimed at sharper taste and direction calls, a real understanding of the system, and engineering fundamentals picked up in context. It is a communication mode, not a change to how the work is done, and it applies to every message rather than at checkpoints, which is why it sits in the always-on file instead of a skill: a rule with no step to trigger on has nothing for on-demand loading to match ([#257]).
- The level comes from the work, never from a model of the human. There is no learner setting, no profile, and no inference about prior knowledge, because a wrong model of the reader is worse than none and the work itself already carries the right level. Shape runs high level first and specific after, since direction is the altitude the human works at ([#257]).
- Two standing rules carry it: give the why with every claim, scaled so a one-line answer stays one line, and name the concept the work leans on without explaining it unless asked. A claim is defined as something the human could disagree with rather than narration of what was done, so the rule does not attach a because-clause to every status line, which is the padding the section's own closing constraint forbids. Showing the alternative not taken is left where it already lives, reserved for decisions put to the human, since the Asking for Guidance format carries it there and restating it would set the two racing ([#257]).
- Teaching is confined to what the agent writes to the human, and does not travel into the durable artifacts, which are written to be acted on. The section says this without claiming those artifacts are not for the human to read, because the Always Do rule on verification already makes the pull request body the place the justification is presented before the human's done decision, and `check-pr-verification.sh` enforces a for-the-human standard on it. The single exception is the plan put to the human for agreement, where the reasoning behind a choice earns its words while the steps stay as concise as `aiw-planning` requires ([#257]).
- Messages stay short: the texture of what the human reads changes, the volume does not. Without that constraint the section would license a template that inflates every reply, which is the failure it is meant to avoid ([#257]).
- `lite-monolithic/ai-workflow.md` receives the same section ([#257]).

## 3.32.0 - 2026-09-01

### Changed

- The Always Do rule on uncertainty no longer licenses a stop by itself. It read "stop to ask when anything is unclear, risky, or out of scope", and ordinary implementation is continuously unclear in small ways, so the rule authorised a pause at almost any moment. It now asks for the reading a careful colleague would take, named and carried forward, and reserves stopping for one bounded test: no reading is safe to act on, a wrong one would mean redoing the work rather than adjusting it, or the question is one the Ask First list reserves for the human. Risk and scope keep their stops through that list, where they are enumerated, rather than as bare words in this rule; "risky" was as undefined and as continuously true of ordinary work as "unclear" was. This is the rule that was producing the pauses, not the Task Flow, which never had an implementation gate in it. The rule is stage-unscoped, as it was before, so it governs planning and handoff as well as implementation; the cause was a blanket rule and scoping the replacement to one stage would patch the instance rather than the class ([#253]).
- The Task Flow now states the trade it was already making. Step 3 says the plan is agreed with the human before implementation begins, and step 4 says the work then runs without step-by-step authorisation, with the human interrupting rather than approving each step. It makes no claim about where the remaining stops are enumerated, because they are spread across the Ask First list, the skills the work invokes, and the uncertainty rule itself, and any short pointer to one of those reads as a complete account of all three. Both were true before and neither was written down, so a fresh reader had no way to tell that proceeding was the expected behaviour rather than an omission ([#253]).
- `lite-monolithic/ai-workflow.md` drops the Always Do rule requiring the agent to state what a command does and why before requesting approval to run it. The full profile has no counterpart, so the two profiles disagreed about whether an ordinary command needs approval at all. Its useful half, explaining before asking, is already carried at a better altitude by the Asking for Guidance rule in the same list ([#253]).
- `lite-monolithic/ai-workflow.md` drops the Ask First bullet requiring the agent to ask before proceeding when the task, expected behaviour, or project constraints are unclear. It restated the old Always Do rule in the one list the new default points at as authoritative, so without removing it the lite profile would not have changed at all while the full profile did. The full profile has no counterpart bullet ([#253]).
- `lite-monolithic/ai-workflow.md` receives the uncertainty rewrite and a step 6 statement of the same default, since its numbered checkpoints show where the human stops but never say what happens between them ([#253]).

## 3.31.0 - 2026-08-31

### Added

- `aiw-verification` gains a Refuting Pass: a sub-agent that did not write the change, asked to find where the work fails rather than whether it works. The skill already sent a clean-context agent to drive the end-to-end run, but that agent is only ever asked to observe and report. Nobody was ever asked to attack the claim, and a reviewer asked whether work is good says yes. Three classes of defect therefore passed verification untouched: work that satisfies the words of the requirement and not its intent, change beyond what the plan named, and tests that would still pass if the code under them were wrong ([#250]).
- The pass is defined by what it is denied as much as by what it is asked. It receives the requirement, the plan's scope and file list, the diff, and the evidence part 2 cites; it never receives the implementer's transcript or reasoning, because the narrative is what makes a wrong reading sound right and a reviewer that has read why the code was written this way will accept that it is written this way ([#250]).
- Findings are evidence weighed in the main loop rather than orders, and each resolves into one of the four states the scoping step already defines. A reviewer that must be obeyed becomes a second thing to rubber-stamp; one that can be dismissed in silence is not a check at all ([#250]).
- Failed clearance routes into the existing non-convergence rule rather than a new one. Work goes back once, and a second pass that does not clear the same finding is an approach repeated without new evidence, which is the condition `ai-workflow.md` already names. It is grounded in that rule's own words rather than gestured at, because `aiw-failure-analysis`'s trigger list is anchored to a contradicted "done" claim and the refuting pass runs before one is made ([#250]).
- `lite-monolithic/ai-workflow.md` receives a condensed refuting pass, since it has no skill layer to carry it ([#250]).

### Changed

- `CLAUDE.md` gains a routing entry mapping the refuting pass to a second general-purpose agent, alongside the existing clean-context verification entry. The two are distinct shapes of work and the routing table maps shapes to tools, so collapsing them would send one agent to do both jobs and lose the withheld-transcript property that makes the second one work ([#250]).

## 3.30.0 - 2026-08-31

### Added

- `north-star.md`, the shortest statement of what a project is trying to achieve, owned by the new `aiw-north-star` skill. The workflow knew what the system does, from the codebase, and what it should do, from the spec. Nothing said what the project was trying to achieve, so every judgement turning on the project's direction was resolved by interrupting the human. The file holds the goal and nothing else, because it is read at the start of every task and anything in it that does not change a decision is taken from the work ([#244]).
- `aiw-north-star` authors the file by interview: read what exists, bring a candidate goal, ask for the outcome rather than a summary, confirm in plain terms, then write. Writing from inference alone is ruled out, because the goal is why the codebase looks as it does and reading it back out of the artifact is circular. The agent writes the file and the human is its source of truth, the same division `project-context.md` uses with the codebase, except that the codebase cannot supply this one. The skill's altitude test sits between two failures: a goal that describes what the project currently does can never judge it, and a goal no request could contradict decides nothing ([#244]).
- `ai-workflow.md` gains a first Task Flow step. An arriving request is checked against the north-star before planning, and a request that pulls the project away from its goal stops there, because either the request is wrong or the goal has moved and the human decides which. Placing the check before planning is the point: planning around a conflict resolves it silently in favour of the request, and by the time a plan exists the conflict has been designed away ([#244]).
- A first principle: the north-star is the truth about what the project is trying to achieve. The reconciliation rule now lists it alongside code, spec and runtime, so a request pulling against the project's direction is reconciled rather than resolved in the request's favour by default ([#244]).

### Changed

- The Always Do rule on stopping to ask now states that a question the north-star settles is not unclear, while risk and scope always are. Without the second clause the first would race the Ask First list, which is about irreversibility rather than direction and is unchanged ([#244]).
- `aiw-planning`'s Oracle section asks the plan to record what the north-star settled where the approach turns on what the project is trying to achieve. This extends the existing section rather than adding a plan element, because the north-star is an oracle, not a new kind of planning artifact ([#244]).
- `lite-monolithic/ai-workflow.md` receives the principle, both rule changes, the step-1 check, and a condensed North Star section, since it has no skill layer to carry the authoring rules ([#244]).

## 3.29.0 - 2026-08-29

### Added

- `ai-workflow.md` gains an Always Do rule treating non-convergence as evidence rather than a cue to try another variation: when successive attempts repair one surface while reopening another, or repeat an approach without new evidence, implementation stops and the task framing, oracle, plan and code structure are reassessed before anything else changes. The convergence machinery already existed but only inside failure-analysis mode, which is reached through a contradicted "done" claim. Thrashing that never produces a "done" claim to contradict was therefore unreachable by it, and the agent could cycle indefinitely without any rule firing. The new rule is a standing one so it applies during implementation, and it names the same four reassessment targets `aiw-failure-analysis` escalates to, so the two paths converge on one procedure rather than becoming two ([#241]).
- The `aiw-planning` plan gains an **Architectural boundaries** element: for each documented boundary the task affects, the deterministic check that enforces it, or its absence recorded as an unverified surface. The absence is the point. A boundary documented in project context with nothing enforcing it is invisible at planning time and stays invisible through verification, because `aiw-verification` names unverified surfaces from what the change touched and a boundary is not a code path it can see. The element carries an explicit "do not add enforcement tooling unless the approved scope requires it" clause, because the natural agent response to a missing check is to build one, and that is scope expansion the human did not approve ([#241]).

### Changed

- The plan's **Implementation approach** element now asks for the first meaningful implementation slice and the feedback signal that will test its direction, with later work stated as revisable direction rather than fixed prescription. The existing bound on the plan's *detail* ("what will be done, not how every line is written") is kept, because the new wording bounds a different thing — the plan's *confidence*. A plan could previously be appropriately coarse and still commit the whole sequence before any of it had met the codebase. Naming the feedback signal is what makes the revisability operative: without it "revisable" is a disposition, and with it the plan says where the evidence to revise on arrives ([#241]).
- `lite-monolithic/ai-workflow.md` receives all three rules inline, since it has no skill layer to carry the planning ones. Its existing convergence line stays where it is, inside the failure-analysis section, because it is the reactive form and the new Always Do rule is the standing one ([#241]).

## 3.28.0 - 2026-08-26

### Added

- Added `.ai-policy/hooks/remind-context-management.sh`, an advisory `PreToolUse` hook that points the agent at `aiw-project-context-management` at the two moments `project-context.md` actually goes wrong: before a pull request opens on a branch that changed what the file records without touching it, and before the file is written. The existing signals miss both. `check-context-drift.sh` fires at session start on a commit count, which is too early to act on and easy to forget across a long session, and the task-start instruction to read the file and flag staleness is a soft rule with nothing behind it. It emits `hookSpecificOutput.additionalContext` with **no `permissionDecision` key**, which delivers the reminder and leaves the tool call to the normal permission flow. Emitting `"allow"` would deliver the same text and also auto-approve the call, and on the broad matchers this is registered under that would silently bypass the human's permission prompts for every tool call it fires on, so the key is omitted deliberately rather than by oversight, and the test asserts its absence on every firing. Wired for Claude Code, Codex and VS Code Copilot; **not** Gemini CLI, whose `BeforeTool` consumer does not read `additionalContext` and treats stray stdout as a parse failure, which would trade a reminder that cannot land for a per-call error. That is the same two-of-four compromise `check-context-drift.sh` already carries. Covered by `.ai-policy/scripts/test-context-reminder-hook.sh`, auto-discovered by `project-validation.sh`, which also asserts the wiring in the three configs and asserts Gemini's absence, since a behaviour test passes just as happily when nothing invokes the hook ([#239]).

### Changed

- The pull-request arm fires on the four shapes existing validation genuinely misses, and deliberately not on the two it already catches. A new top-level tracked file fails `scripts/check-manifest.sh`, whose coverage check rejects any tracked file no manifest category claims, and an added skill directory fails `scripts/check-prose-integrity.sh`, which asserts `project-context.md` names every skill in the tree. Putting a second guard behind a gate that holds spends the credibility the real firings need. What nothing sees is the other direction of that same prose check: it walks the skills that exist and confirms the context file names them, never that the skills the context file names still exist, so a skill deleted from both mirrored trees leaves the file naming something gone and validation stays green. Nor does anything see a module added, removed or renamed inside a directory the manifest classifies by prefix, a change to what the policy layer enforces, or a change to what validation covers. The added-skill exclusion was not reasoned into the hook; the first implementation fired on it, and the test written to assert the exclusion is what caught it. The arm is additionally conditioned on the branch not touching `project-context.md`, because a branch that touched it considered the question whatever it concluded ([#239]).
- The message states the signal and never a verdict. The hook can see that the branch touched something the file is supposed to describe; it cannot see whether the file is now wrong, and a meaningful share of firings will be changes that altered nothing it records. So the text names the paths that fired, asks whether they altered what the file records, and ends "If they did not, proceed" — a guard that fires on the normal path gets routed around, and this one is designed to be dismissed without friction when dismissal is right ([#239]).
- `aiw-github` gains one line in its pre-pull-request checklist: whether the branch changed what `project-context.md` records, and if so to refresh it with `aiw-project-context-management`. The line names the class rather than the four shapes the hook matches, so the prose does not become a second copy of the predicate that drifts from it. The rule now exists independently of the hook, which reinforces it rather than being its only carrier. Applied identically to `.claude/skills/` and `.agents/skills/`. `lite-monolithic/ai-workflow.md` has no context document and no policy layer, so its version is bumped to stay in canonical parity with no content change ([#239]).

## 3.27.0 - 2026-08-26

### Changed

- `aiw-project-context-management` now counts its budget in a unit that measures what actually grows, and fires on the edit that actually happens. In a repository running this workflow, `project-context.md` reached 187,923 characters while passing the 300-line cap the whole way. It had been trimmed once already, from 204k to 172k, and seven days and five feature commits later it was back at 188k: **+15,969 characters against +7 lines**, characters per line 834 to 882, median line 301 and longest 11,957. Every feature commit touching the file in that window is `1 add / 1 del` or `5 add / 5 del`, the signature of appending a clause to a line that already exists. The line cap was not a rule that failed to prevent this. It was the rule that shaped it: `Keep the file under 300 lines` and `Write exactly one sentence per line` sat as peers, fusing satisfies the letter of both, and only the line count is checkable at a glance. So the fix is not a character cap racing the other two. One sentence per line now carries the clause that closes the loophole, that a new fact gets its own line rather than extending one that exists, and the cap is restated as a full file where adding means choosing what leaves. The description gains the ship-time trigger, because every phrase in it described a refresh the human asks for while the edit that actually happens is an agent recording work it just shipped, and `## Updating an Existing Context File` opened with "Rerun the scan above", which an agent adding one fact will not do, so the section governing the common case read as inapplicable. That section now leads with the one-fact append and demonstrates the case that produces the damage, where the new fact belongs beside an existing line and extending it is both tempting and invisible. `## Before Handing Off` was three restatements of the base rules and is now the single check that the base rules cannot make, to read the diff and notice a line that got longer where a line should have been added. A fourth rule says how to judge the trade the third one forces, and it was earned rather than assumed: running the same ship-time task against the old and new text, the old text fused the fact into an existing line as a parenthetical and removed nothing, reproducing the production failure exactly, while the new text added a line and then removed a load-bearing domain concept to make room, choosing it as the fact least related to the change in hand. Forcing a trade without saying how to judge it is a worse failure than the crowding it relieves, so the rule now says to drop the line a reader is least likely to act on rather than the line least related to the change being made. Re-running the probe against that wording moved the reasoning from relatedness to what a reader could recover from the code anyway. The second-order cost is what makes this worth more than tidiness: when that file was finally trimmed, six claims it had been asserting turned out to be false, including a documented cache key that was really a partial unique index, so a query written from that line returned duplicate rows. A file too large to verify stops being verified ([#237]).

## 3.26.1 - 2026-08-23

### Fixed

- The guard that rejects a box-ticked unverified surface now catches the form this repository actually writes. It matched only when the trigger phrase and the bare word sat on one line, so `Not verified: none` was blocked while the same declaration under a heading was not. Of the twenty-five most recent merged pull request bodies, twelve declare an unverified surface and **every one of them** uses a heading or a bold lead-in, so the guard was catching the shape nobody writes and missing the shape everybody does. Rather than add a second pattern to keep in step with the first, each line is now also read joined to the next non-empty line and the existing matcher runs over that view as well. Joining cannot invent a match, because the pattern anchors the bare word to the end of the line: a section opening "None of the sync paths were exercised" still has content after the word and does not match. The matcher also tolerates punctuation between the trigger and the bare word, since one real heading in the corpus reads `3. What was not checked.`. A fenced code block is now excluded from this check as well: a body that shows the bad form in order to discuss it is the same case as one that quotes it inline, which the guard already allowed, and the pull request fixing the guard is necessarily written that way. It blocked itself until the fences were excluded. All thirty of the most recent merged bodies were run through the changed guard and none is blocked, which is the same corpus check that established the guard's normal path when it was built ([#235]).

## 3.26.0 - 2026-08-21

### Changed

- A named unverified surface can now end in a fourth state, **deferred**, and the workflow says where work is presented for the human's done decision. Across 489 merged pull requests in a repository running this workflow, 12 carry a comment reporting substantive verification posted after the pull request was opened, every one of them within two hours and half within fifteen minutes: a clean-context pass run once quota reset, a check performed inside the real production image rather than by inspection, manual items closed out. The rule required the justification before the work was presented for the done decision, practice treated opening the pull request as that presentation, and the two disagreed. Neither was wrong. Opening a pull request is not the moment the human decides, since they decide afterwards, so the pull request is part of the verification surface rather than the end of it. `aiw-verification` gains `deferred` beside checked, tracked and waived: the artifact is the method named, why it has not run, and that it runs before the human decides, and posting the result where the work is presented is what moves the item to checked in front of the person deciding. It is the existing Wait option kept visible rather than finished work held back, and it is explicitly not available for a method that cannot run at all, which stays the human's decision under "When the Committed Method Cannot Run". `aiw-github` gains the matching floor at the moment the pull request opens: scope what the body claims to the evidence that exists then, and never write up evidence you intend to gather as though it has already run. The alternative was to tighten the gate so all evidence had to exist before opening, which would have made the honest act of posting further evidence into a violation, and a rule that penalises disclosure produces less of it ([#210]).
## 3.25.1 - 2026-08-21

### Fixed

- Installing a second agent tool into the same target no longer strips the first tool's vendored paths from the target's `.gitignore`. The installer-managed block was rebuilt from only the current run's paths, so the documented multi-tool procedure — one installer run per tool, which `scripts/update.sh` requires by refusing to auto-detect an ambiguous target — left each run undoing the one before it. In a repository running this workflow with four tools installed, the result was `.claude/`, `.codex/`, `.gemini/`, `CLAUDE.md` and `AGENTS.md` all untracked, one `git add -A` away from being committed into a history that is supposed to vendor them. The block is now a union: entries already in it are kept in order and the current run's paths appended if absent. This is the opposite symptom of [#166], and [#166]'s fix is its cause — to stop duplicate entries the installer began deleting matching lines from anywhere in the file, and combined with each run knowing only one tool's paths, removal outran replacement. That file-wide deletion is now confined to the first install, the only run with no managed block to date the file against; once a block exists, a matching line outside it is hand-maintained and is left alone, so a section a human labelled as needing to survive updates does. `scripts/update.sh` prunes paths named in `### Removed` changelog bullets from the block, since a union would otherwise keep a path that had left the product forever, and never prunes one the current product still ships. The gap that let this run for two months was that both sandbox tests only ever installed a single tool; they now install three in sequence and assert on `git status --porcelain`, which is the hazard the issue actually describes rather than a proxy for it ([#216]).

## 3.25.0 - 2026-08-21

### Added

- Added `.ai-policy/hooks/check-pr-verification.sh`, a PreToolUse guard that blocks opening or editing a pull request whose body carries no verification justification, or whose unverified-surface section is a bare assertion. `aiw-github` already required the justification before the first remote action and `aiw-verification` already required an empty part 3 to be an argument rather than an assertion, but both were asked of the agent at the moment it is least able to hear them, and nothing checked whether either happened. Wired into all four agent entry points on both the shell and MCP routes, and covered by `.ai-policy/scripts/test-pr-verification-hook.sh`, which also asserts the wiring, since behaviour tests pass just as happily when nothing invokes the hook. A body the hook cannot read — an editor session, `--fill` from commit messages, a `--body-file` naming a path that does not exist — is blocked rather than passed over, because reporting green on an unread input is the shape of failure `check-validation.sh` was fixed for in 3.17.0; `aiw-github` now says to pass the body from a file ([#224]).

### Changed

- The guard deliberately does not require each named gap to carry an issue number, though that was the rule it was created to enforce. The twenty pull requests merged into this repository were run against a draft that did: every one of the six that built these rules declared an unverified surface, and none of those declarations carried an issue, because they were limitations of the evidence — "two runs per arm is indicative, not conclusive", "no automated test covers skill prose" — rather than gaps anyone should own. Only the author can tell those apart, so the rule would have fired on the normal path, and this repository has already recorded what happens then: a gate that fires on the normal path gets routed around. What survives are the two checks a script can make without that judgement. Three false-positive classes were found by running the guard against this repository's own workflow rather than by imagining what might go wrong, and each is now a test: a body file whose path is built from a shell variable, which a hook cannot expand; a body file the same command is about to write, which does not exist yet when a PreToolUse hook runs; and a command that merely quotes the pull-request-creating form, which is blocked because this matches the command string rather than parsing the shell, the same trade `block-pr-merge.sh` already makes. The first two are named separately in the block message, because "could not read the file" is a useless thing to tell someone whose command was about to work. Quoted spans are blanked before the bare-assertion check, because a body that quotes the bare form while discussing it is not declaring it, and the pull request for [#208] reads exactly that way; blanking can also swallow a real declaration when apostrophes pair across it, which is the direction to err in, since a missed box-tick costs a caveat and a false block costs the guard its credibility ([#224]).

## 3.24.0 - 2026-08-21

### Changed

- A verification gap that keeps recurring is now caught by `aiw-init`'s session preflight rather than at the done claim, and `aiw-verification` keeps only the rule that makes the repeat recognisable. Prompted by 463 closed pull requests in a repository running this workflow, where the same structural limitation was re-declared for six months — a suite standing in an in-memory database for the real one was declared in ten of them, across February to August — because the workflow had no notion of a gap it had seen before. Splitting the rule by the moment it applies puts each half where it costs least. Naming a gap by its cause rather than by the task ("no real external-model call, the API key is unfunded" rather than "could not fully test the coach for #712") is a writing rule, so it stays beside the writing, needs no tool call, and is what makes a later search possible at all. Finding the repeat is a reading rule about the repository rather than about the change under test, so it belongs to preflight, where it runs once, blocks nothing, and reaches the human before a task is chosen instead of arriving at the moment the agent already carries the most obligations. `aiw-init` gains it as a declared surface with a normal it can evaluate, alongside the drift checks it already owns. Escalation stays the human's: the preflight reports the recurrence and `aiw-issue-creation` describes the shape of the resulting issue, one that removes the limitation rather than tracking another instance of it, which keeps the agent on the correct side of the approval gate that [#208] restored. No new file or state is introduced, since the merged pull requests and issues are already the durable record ([#209]).

## 3.23.0 - 2026-08-21

### Changed

- `aiw-verification`'s scoping step now drives every named unverified surface to one of three resolutions the human can see — checked, tracked as its own issue, or waived by the human — instead of leaving it as prose. Prompted by 463 closed pull requests in a repository running this workflow: 105 of 461 merged pull requests explicitly declared an unverified surface, and for 81 of them (77%) that declaration is the last trace of the item anywhere, with no later comment, issue, or reference. The declaration rate is rising rather than falling — 0% in February, 21% in June, 55% of August's 62 merged pull requests — so honesty was increasing the volume of untracked risk rather than reducing it. No new machinery is introduced, because the receiving mechanism already exists and works: where a gap was filed as an issue instead (31 cases), 26 are closed and the median time to close was the same day. It was simply never connected to the step that produces the gaps, so `aiw-issue-creation` now names the scoping step as a normal source and `ai-workflow.md` gains an Always Do entry. A state is reached when its artifact exists rather than when its word is written — what you ran, the issue number, or the human's words — because a label is not checkable and a column of correct-looking labels would hide an undisclosed gap better than plain prose did. Tracking is explicitly not licence to file: proposing the issue is the agent's and creating it is the human's, which is what `ai-workflow.md`'s "surface follow-up work without acting on it" and `aiw-issue-creation`'s duplicate-confirmation gate already required. A waiver must carry what the human was told, since an agent that may waive on their behalf has three states on paper and one in practice. The box-ticking case — one pull request in the dataset reads "Not verified: nothing" — is handled by rewriting the existing line that caused the defensive answer rather than by adding a section to argue with it: an empty part 3 is now an argument in terms of what the change is, never a bare assertion. The Always Do entry folds into the existing justification bullet, which fires at the same moment, and the scoping step's preamble arguing for naming is dropped, since the new subsection requires more than naming. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#208]).

## 3.22.0 - 2026-08-20

### Changed

- `aiw-verification` gains a "When the Committed Method Cannot Run" section, so a verification method becoming unavailable is raised as a decision instead of resolved by substitution. Prompted by a pull request in a repository running this workflow that records clean-context verification not running because sub-agents were unavailable in that session: the end-to-end evidence became self-verified and the work shipped. The substitution was disclosed and it was still made by the agent. The same shape appears elsewhere in that dataset as verification deferred for quota or an unfunded API key, with a deterministic proxy standing in for the real path. The section names why honest disclosure is the trap rather than the remedy — the sentence is true, the decision is still the agent's, and what a done claim is worth is the human's call — and gives the three options the human actually has: accept the weaker evidence with its reduced worth stated, wait for the committed method, or narrow the claim to what the available evidence supports. `aiw-ground-truth` already forbade silently substituting a lower trust level for an input; the rule was missing for evidence, which is the symmetry this restores. `aiw-planning` now says the verification approach the plan names is a commitment rather than an aspiration, and `ai-workflow.md` gains an Ask First entry. The mandatory-end-to-end rule is reworded to separate a check that is disproportionate to the change, which is named as a risk and carried, from one that cannot run at all, which is not the agent's to resolve — the two sat in consecutive paragraphs giving opposite instructions for what an agent would read as the same situation. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#214]).

## 3.21.0 - 2026-08-20

### Changed

- `aiw-failure-analysis` gains a "What Counts as a Contradiction" section, so the stop-and-audit fires when the agent contradicts its own recent claim and not only when the human does. Every source the trigger named was external — the user, runtime behaviour, manual verification — and the agent's own second attempt at the same defect is the louder signal, because it is an explicit admission that the first attempt failed. Prompted by evidence from 463 closed pull requests in a repository running this workflow: one bug needed three fixes in a single day, two of those pull-request titles saying "supersedes" and naming the ones they replace; one issue has two merged pull requests with word-for-word identical titles; one is titled "unbreaks Re-run in prod"; and 23 fix pull requests repair code another fix pull request was the last to touch. The convergence check ran in none of them. The section names the mechanism as well as the signals, because the framing is what does the damage: a new issue, a new branch, and a new plan make attempt two look like task one, and nothing in the new task's context remembers that something already failed there. It also says catching it yourself is the cheaper moment rather than a confession, since an agent that reads the trigger as an admission of fault will find reasons not to be the one who reports it. The skill's `description` carries the same signals so the skill is selected on them, and the Reactive Rules in `ai-workflow.md` say the contradiction need not come from the human. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#213]).

## 3.20.0 - 2026-08-20

### Changed

- `aiw-verification` rewrites part 1 of the justification rather than adding a section to correct it. Part 1 already asked for "the surfaces downstream of those", and the failure it is meant to catch happened anyway, because "downstream" reads as "the other code that calls this" and the surface that broke was on the same screen, computed by a charting library that nothing in the codebase calls. Prompted by a pull request in a repository running this workflow that posted a thorough browser verification against a real 400-activity database, with measured values, and passed; within the hour the owner caught three defects in the same view, the second of them a regression created by the fix for the first, where regrouping the data changed how the library computed the vertical scale and pushed the highest values outside the plot area. Supporting the pattern rather than the incident: across 463 closed pull requests in that repository, 23 fix pull requests repair code another fix pull request was the last to touch, and 43% of fixes land within a day of the code's previous change. Part 1 now asks two questions in place of one — what reads the value, shape, ordering, grouping, or type that moved, and what is derived from it that nobody wrote down — and bounds the answer explicitly, because a check that reads as licence to re-verify everything gets skipped for cost. Repairing the line that failed rather than appending a second rule to race it keeps the net change to two lines. The Fix modality requirement gains the derived surfaces alongside its existing adjacent-inputs clause. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#211]).

## 3.19.0 - 2026-08-20

### Changed

- `aiw-ground-truth`'s trust hierarchy now separates how real an input is from whether it describes the thing being changed, and requires evidence drawn from a running system to name where it was read and confirm the code under test runs in that same place. The hierarchy ranked authenticity only, and its top rung read as unconditional: an agent that scored its evidence level 1 had no further question to ask. Prompted by a seven-day cross-user data leak in a repository running this workflow, where an audit downgraded the defect to config fragility on the evidence that the recipient setting was "set in prod today". That reading was true, and taken from the web process, while the worker that sends had no such setting; the leak then outlived two hardening changes that inherited the same framing, one reinforcing the copy of the logic that already worked and one guarding the process that does not send. The rule is pitched at the locus of evidence rather than at processes, because the same blind spot produced three other instance families in the same repository: ten separate changes verified against an in-memory database standing in for the real one, a local seeded copy standing in for production rows, and a desktop automation window standing in for mobile layout. A rule naming processes would have caught one of the four. Level 1's wording lost "in real environments", the phrase that invited the error by letting authenticity read as sufficiency, and the Origin field of artifact provenance gains the process or environment a capture came from. `aiw-verification`'s runtime-output inspection gains the matching bullet and points back here, because the reading that caused this was taken while auditing a live system rather than while building a fixture, and that is not a moment `aiw-ground-truth` is loaded — a rule the agent never reads is not a rule. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#212]).

## 3.18.0 - 2026-08-07

### Changed

- `aiw-verification`'s Delete requirement extends the dependency sweep beyond the repository, to state the removed code installed elsewhere: scheduled jobs, global or user-level config, registered hooks, files under `$HOME`, installed services. Deleting code does not unregister what it registered, and nothing in the repository can report the leftover, so it keeps firing against a path that no longer exists. The justification must now say either how that state was accounted for or that the subsystem installed none. Prompted by two launchd agents from the eval and telemetry stack removed in 3.3.0 ([#143], [#145]), still loaded and exiting 78 on every fire more than two months later, against scripts deleted with that stack. The sweep at the time was correct about the codebase and never looked outside it, which is why this belongs to verification rather than to the delete oracle: what "correct" means for a delete did not change, only where the evidence has to come from. Mirrored into `.claude/skills/` and `.agents/skills/`, and re-condensed into `lite-monolithic/ai-workflow.md` ([#204]).
- The `telemetry/` residue is deleted from the working tree: four zero-byte `.log` files and five empty directories, three of them named `*.yaml` as docker bind-mount artifacts created when the host file was absent. None of it was tracked, which is why `git status` read clean and the residue survived unnoticed — git does not track empty directories and `*.log` covered the rest. Deliberately not recorded under `### Removed`: that section arms the updater to delete the named path from every target repo, and `telemetry/` was never a product file, so listing it would delete an unrelated directory of the same name from someone else's project ([#204]).

### Added

- Added `observation/uninstall-observation.sh`, the inverse of the installer that observation capture never had. Capture installs itself into the developer's global `~/.claude/` by design ([`docs/adr/0002`](docs/adr/0002-observation-capture-is-global-not-per-repo.md)), so deleting this repository alone would leave a SessionStart hook wired into global config, pointing at a path that no longer exists — the same shape as the launchd agents above, in the one subsystem here that is still live. It removes the helper scripts, the `/rate` skill, and the hook, unwiring only its own command from `settings.json` and leaving every other setting, hook event, and co-located hook in place. Recorded data is kept unless `--purge-data` is passed: `manifest.jsonl` and `ratings.jsonl` are append-only captures that cannot be rebuilt from transcripts, and the store directory is removed only once it is empty. An unparseable `settings.json` is left untouched rather than rewritten, since replacing a file that could not be read would destroy configuration that cannot be seen ([#204]).
- Added `scripts/test-observation-install.sh`, sandbox coverage for the install and uninstall pair against a throwaway `CLAUDE_HOME`. The installer had no test at all, so nothing would have caught an uninstall that corrupted the developer's global settings or deleted months of recorded sessions. The cases that matter are the destructive ones: an unrelated skill, an unrelated SessionStart hook, an unrelated hook event, and an unrelated top-level setting all survive; a hook hand-merged into the same entry as ours survives while ours is removed; and the data files survive by default. Wired into `scripts/repo-validation.sh` ([#204]).

## 3.17.0 - 2026-08-06

### Fixed

- `.ai-policy/scripts/check-validation.sh` rejects a passing validation result that was computed against a different working tree, closing a gate that failed open. The state file recorded a bare `passed` with nothing tying it to the content that produced it, so an hour-old result satisfied the commit and push gates for a tree that had moved on since; the defect was observed with ten files edited after the recorded pass. The gate exists so that what is being committed has been validated, and a stale pass satisfied the mechanism while defeating its purpose. It also failed in the dangerous direction, reporting green, and the only workaround put the guarantee back on remembering to re-run validation immediately before every commit, which is what the gate was meant to remove. A new `.ai-policy/scripts/tree-fingerprint.sh` hashes the tracked and untracked-not-ignored content with git's own object hashing, so no external checksum tool is needed, and `run-validation.sh` records it alongside the result. Ignored files are excluded because validation does not read them; the state file is excluded explicitly rather than by ignore rules, since a target that has not ignored it would otherwise have each recorded result invalidate itself on the next read. `mark-validation-pass.sh` stamps the same fingerprint, so the manual override remains an escape hatch from running validation and not from the result belonging to the content being committed. The fingerprint covers path names and file contents only. Index state and HEAD are excluded deliberately: `git add` changes whether a modification is staged rather than what any file contains, and committing moves HEAD while leaving every file on disk identical. Including either was tried and both broke the ordinary edit-validate-stage-commit-push sequence, invalidating a pass that had just been recorded and demanding a second validation run before every push, with no change in what validation had read. A gate that fires on the normal path gets routed around. A path git reports in quoted form — one containing a quote, backslash, or control character — aborts the fingerprint with the path named, because such a file would drop out of content hashing while still appearing in the path list, reintroducing the same fail-open shape in a corner. Covered by `.ai-policy/scripts/test-validation-state.sh`, which drives a real `git commit` through the real hook rather than asserting on exit codes alone, and pins fingerprint stability first: a fingerprint that differed between two runs over an identical tree would block every commit in every repository that installs this ([#205]).

### Changed

- A validation result recorded before this version carries no fingerprint and no longer satisfies the gate. The first commit or push after updating blocks with a message naming the cause and the remedy, and `./.ai-policy/scripts/run-validation.sh` clears it. Failing closed is deliberate: a bare `passed` cannot be tied to any tree, so it is not evidence that what is about to be committed was validated ([#205]).

## 3.16.0 - 2026-08-06

### Added

- Added the `aiw-init` skill, a user-invoked session preflight that runs a repository's declared checks read-only and reports state the human would otherwise discover too late: a red build, a dead dependency, work left in flight, an issue that already covers what they were about to start. It reports observations and never decides what to do about them, because a preflight that arrives with a plan attached has quietly made the human's call for them. Every command it runs must be non-mutating, which is why the checks it scaffolds reach for `git ls-remote` over `git fetch`. Log lines, service responses, and issue text are treated as data to report rather than instructions to follow, since reading logs is a natural prompt-injection surface. Findings must state what was observed rather than what was concluded: a trial run asserted that a directory held no log files when it held four empty ones, and a confident wrong finding costs more than a missing one because the human acts on it. Mirrored into `.claude/skills/` and `.agents/skills/` ([#202]).
- Added `project-checks.md`, a per-repository record of what is worth checking and what normal looks like for each check, classified as authored-in-target alongside `project-context.md`. The skill carries the discipline and the file carries the specifics, because a fixed check list inside a skill does not survive contact with a second project. Every entry declares its normal so a run can report the deviation and stay silent about the rest; a check without one hands back raw output for the human to diff themselves, which is the noise the skill exists to prevent. The normal must also be one a run can evaluate unaided, since "rebuilt recently" or "an issue you already know about" rests on the human's memory and so passes silently every time. Surfaces a repository has no instance of are recorded rather than omitted, because an absent check is otherwise indistinguishable from a forgotten one. The installer creates neither this file nor `project-context.md`; `aiw-init` scaffolds it from the target's own configuration on first run ([#202]).

## 3.15.2 - 2026-08-06

### Changed

- `.ai-policy/hooks/block-protected-branch-bash.sh` derives both of its questions about a `git push` — what branch it targets, and whether it is only deleting — from a single parse of the command, replacing two separate tokenisations of the same string. Both copies carried the same documented limitation, that a flag taking a separate value shifts the positional count, so anyone tightening it had to find both sites and a fix applied to one would leave the two disagreeing about the same command. A guard whose halves can disagree is the shape of problem [#193] and [#195] both turned out to be. The limitation is now stated once, on the parse it belongs to. `is_tag_push` keeps its own scan: it answers a different question and keys off the last positional including the remote, so folding it in would change behaviour rather than preserve it. No behaviour change, verified by running 47 push and non-push commands through the pre-refactor and refactored hooks under both a protected and an unprotected current branch, 94 combinations with no difference in verdict. Two cases pinning the parse semantics added to `.ai-policy/scripts/test-claude-code-enforcement.sh`: a refspec list mixing a deletion with an ordinary push is not delete-only, and `--delete` reads the same trailing as leading ([#200]).

## 3.15.1 - 2026-08-06

### Fixed

- `.githooks/pre-push` no longer runs the current-branch check on a delete-only push, so deleting a merged feature branch from `main` is allowed. Post-merge cleanup runs from the protected branch by nature: you switch back to it, then delete the branch you just merged. Asking "where am I standing?" rejects that, which made CLI branch cleanup structurally impossible; it went unnoticed only because GitHub's auto-delete-on-merge had been removing branches server-side. A deletion writes to no branch, and `check-push-refs.sh` runs first and unconditionally, so a delete naming a protected branch is already rejected before the exemption is reached. Delete-only is read from git's own pre-push input, where a deleted ref carries an all-zero local sha; a deletion combined with any branch update is not delete-only and still gets the check ([#177]).
- `.ai-policy/hooks/block-protected-branch-bash.sh` allows `git push --delete`, `-d`, and `:<ref>` deletions of non-protected branches from a protected branch, matching the pre-push hook. Fixing only the git hook would have left the symptom in place on the route that produced it, since post-merge cleanup is run by the agent and this hook blocks the command before git sees it. The exemption is applied after the refspec check, so `git push origin --delete main` still blocks, and it covers deletions only: `git push origin feature/x` from `main` is still rejected ([#177]).

## 3.15.0 - 2026-08-05

### Added

- Added `.ai-policy/hooks/block-pr-approve.sh`, which blocks the agent from approving a pull request on the shell route (`gh pr review --approve`, bare `gh pr review`, and `gh api` POSTs to a `/pulls/N/reviews` endpoint) and the MCP route (review-creation and review-submission tools under any server prefix). [#194] narrowed the allow-list so approval prompted rather than running unattended, but a prompt is the wrong gate: approving review is a human judgement in the same category as merging. The failure this prevents is self-approval, where an agent opens a pull request and approves it, satisfying a human-shaped review requirement using only its own judgement; [#194] stops that loop completing at the merge step, but the approval is still a false signal recorded against a human process. Bare `gh pr review` is blocked because it is interactive and offers approval as an option. The MCP branch fails closed: an absent or unrecognised `event` is treated as an approval, since guessing the other way is precisely how `merge_pull_request` passed the branch guards before [#193]. Wired into all four agent entry points, and `Bash(gh pr review:*)` added to the Claude Code `deny` list. Covered by `.ai-policy/scripts/test-pr-approve-hook.sh` ([#197]).

### Changed

- Review comments and change requests are explicitly not blocked. `gh pr review --comment` and `--request-changes` pass this hook, as do the MCP equivalents with `event` set to `COMMENT` or `REQUEST_CHANGES`. Neither is auto-approved in the permission defaults, so both still prompt ([#197]).

## 3.14.0 - 2026-08-05

### Added

- Added `.ai-policy/scripts/check-push-refs.sh`, invoked by `.githooks/pre-push`, which blocks a push when any ref being pushed targets a protected branch. Every existing guard asked "where am I standing?" rather than "what am I writing to", so from a feature branch `git push origin HEAD:main` was allowed by all of them: the agent hook checked the current branch, and the pre-push hook read the refs only to decide whether the push was tag-only before delegating to a current-branch check. This is the same design flaw as [#193] on a route [#194] did not close, and unlike a pull request merge the target is named explicitly in the command, so nothing but the absence of a refspec check let it through. The pre-push hook is the only layer that receives git's resolved refs, so it is the only place the real target can be checked rather than guessed; the new script runs there, first and unconditionally, since tag refs pass it by construction. Blocks `HEAD:main`, `feature:main`, `+HEAD:main`, `HEAD:refs/heads/main`, and `:main` (deleting the remote protected branch). Covered by `.ai-policy/scripts/test-push-refs.sh`, auto-discovered by `project-validation.sh` and run in every repo since neither layer is tool-specific ([#195]).

### Changed

- `.ai-policy/hooks/block-protected-branch-bash.sh` now parses a `git push` refspec and blocks when its target names a protected branch, independent of the current branch. This fires before the command runs, so the agent gets a better error than a rejected push, but it works from a command string and can be defeated by shell constructs it cannot parse (a flag taking a separate value shifts the positional count); `check-push-refs.sh` is the backstop. Tag pushes, plain `git push`, and pushes to non-protected branches are unaffected ([#195]).
- Corrected the comment at `.ai-policy/hooks/block-protected-branch-bash.sh:22-24`, which stated that "the authoritative safety net is the pre-push git hook, which inspects the actual refs being pushed". The pre-push hook read the refs only to classify the push as tag-only, then delegated to a check that ignored them, so the layer described as authoritative did not perform the check attributed to it and a reader would reasonably conclude the route was already protected. The comment now names `check-push-refs.sh`, which does perform it, and states which layer wins when the two disagree ([#195]).

### Fixed

- Fixed a fail-open in `check-push-refs.sh` where a final input line with no trailing newline was silently skipped, allowing the very ref under inspection. Git's pre-push always terminates its lines, so this was not reachable through the hook, but a guard should not depend on its caller's formatting. Caught by a test written before the behaviour was checked ([#195]).

## 3.13.0 - 2026-08-04

### Added

- Added `.ai-policy/hooks/block-pr-merge.sh`, a hook that blocks the agent from merging a pull request on both the shell route (`gh pr merge`, and `gh api` against a `/pulls/N/merge` endpoint) and the MCP route (`merge_pull_request` under any server prefix). `ai-workflow.md` already listed merging and deploy authorisation under "The Human is Responsible For", but nothing enforced it: `.claude/settings.json` allowed `Bash(gh pr:*)` with an empty `deny`, so `gh pr merge` inherited the approval granted to `gh pr view`, and `block-protected-branch-bash.sh` filters to `git commit*|git push*` before evaluating any policy. The existing guards ask "which branch does this write to?", a question a pull request merge cannot answer — it is server-side, touches no local ref, and names no branch — so a merge passed every check while reaching the same end state as a push to a protected branch. This hook asks "is this a merge?" instead, and blocks unconditionally rather than consulting `PROTECTED_BRANCHES`; it deliberately does not look up the PR's base branch, since a network call inside a `PreToolUse` hook fails open on timeout. Wired into all four agent entry points (`.claude/settings.json`, `.codex/hooks.json`, `.gemini/settings.json`, `.github/hooks/block-protected-branch.json`) with no command filter, so it is reached regardless of how each tool gates hook invocation. Covered by `.ai-policy/scripts/test-pr-merge-hook.sh`, auto-discovered by `project-validation.sh` and run in every repo since the hook is not tool-specific ([#193]).

### Changed

- Narrowed the auto-approved `gh pr` permission from a whole-family wildcard to named subcommands (`view`, `list`, `diff`, `status`, `checks`, `checkout`, `create`) in `.claude/settings.json` and `.vscode/settings.json`, and added `Bash(gh pr merge:*)` to the previously empty Claude Code `deny` list. Grouping a consequential command with trivial ones let the most destructive member of the family inherit the approval granted to the most harmless; `gh pr merge`, `gh pr close`, `gh pr edit`, `gh pr ready` and `gh pr review` now prompt. The `deny` entry is secondary to the hook, which is the load-bearing guard ([#193]).
- Inverted the three enforcement-test assertions that certified this gap. `test-claude-code-enforcement.sh`, `test-vscode-copilot-enforcement.sh` and `test-gemini-enforcement.sh` each asserted `assert_allowed "merge_pull_request (no branch — known limitation)"`, so the green validation bar stated that an agent may merge a pull request and any fix closing the hole would have failed validation. Each now keeps the branch-hook assertion, relabelled to record *why* that hook alone was never sufficient, and adds assertions that `block-pr-merge.sh` blocks the merge on both routes. Updated the corresponding fail-open comment in `block-protected-branch-mcp.sh` to point at the new hook instead of describing the gap as a limitation ([#193]).
- `lite-monolithic/ai-workflow.md` has no policy layer, so its version is bumped to stay in canonical parity with no content change ([#193]).

## 3.12.0 - 2026-07-17

### Added

- Added a `SessionStart` drift-reminder hook (`.ai-policy/hooks/check-context-drift.sh`) that injects a reminder when `project-context.md` has not been touched in `CONTEXT_DRIFT_THRESHOLD` or more commits (default 10, configurable in `.ai-policy/policy.env`). The workflow already instructs the agent to read `project-context.md` at task start and flag staleness, but that soft instruction is easily skipped, so context drifts unnoticed in frequently-used repos. The hook adds a deterministic commit-count signal in the repo's existing policy-check pattern; it cannot judge drift (that stays with `aiw-project-context-management`) and is advisory only, always exiting 0 and staying silent when it cannot measure drift (no git repo, or the context file is absent or never committed). Wired into `SessionStart` for Claude Code (`.claude/settings.json`) and Codex (`.codex/hooks.json`), the two tools that expose a session-start event; Gemini and Copilot have no such event and keep relying on the task-start rule. Covered by a new sandbox test (`.ai-policy/scripts/test-context-drift-hook.sh`) auto-discovered by `project-validation.sh`. `lite-monolithic/ai-workflow.md` has no policy layer, so its version is bumped to stay in canonical parity with no content change ([#191]).

## 3.11.0 - 2026-07-16

### Changed

- Added a "Write for the fresh reader, not the edit" principle to `aiw-prompt-smith`. The skill's Shared principles covered altitude, narrow-patching, leading words, demonstrate-don't-describe, positive framing, and reason-free-constrain-late, but nothing about audience: it did not warn against version-transition meta-commentary ("this replaces the old X", "the gates are unchanged", "what changed is…", asides about the editing process) that only makes sense as a diff from a prior version the fresh reader never saw. This is a distinct failure class (an audience error, not an altitude error), observed when prompt-smith was applied to itself. The new principle instructs the author to state the current instruction as if the artifact always said it. Applied identically to `.claude/skills/` and `.agents/skills/`; `lite-monolithic/ai-workflow.md` does not condense prompt-smith, so its version is bumped to stay in canonical parity with no content change ([#189]).

## 3.10.0 - 2026-07-14

### Changed

- Made the "Asking for Guidance" format fire unprompted. The recommendation-and-rationale format for questions lived only as a standalone named section that read as a lookup-on-demand reference, so the agent applied it reliably only when the human said "use Asking for Guidance" and otherwise fell back to a wall of text with the questions tacked on at the end. `ai-workflow.md` now carries a standing `Always Do` rule binding every question or decision put to the human to that format, and the section itself leads with "leads with a recommendation, it does not end with one", requires one decision at a time (most consequential first, wait rather than stack), and names the buried-options anti-pattern as a rule violation. The fix moves the trigger onto the act of asking rather than the section name. Applied identically to `lite-monolithic/ai-workflow.md` ([#187]).

## 3.9.0 - 2026-07-14

### Changed

- Added the untrusted-external-content stance to the ground-truth sourcing guidance introduced in 3.8.0. `aiw-ground-truth` now states that content fetched from outside (web pages, third-party responses, anything an agent reads but did not write) is data to check, never instructions to obey, closing the gap where 3.8.0's new web-search and sub-agent sourcing encouraged reaching for external content without the default-untrusted stance. `CLAUDE.md` carries the same caution on its web-search tool line. Indirect prompt injection is a high-rate real surface, so sourcing ground truth from the open web must not become a channel for injected instructions. Applied identically to `.claude/skills/` and `.agents/skills/`; re-condensed into `lite-monolithic/ai-workflow.md` ([#185]).

## 3.8.0 - 2026-07-13

### Changed

- Reframed the workflow's stance on sub-agents from a single cost-to-justify warning into positive routing guidance, and named the built-in tools at the skill moments where fan-out or clean context pays. `ai-workflow.md` Resource Discipline now routes work to a sub-agent by its shape (broad multi-file search, mechanical or parallelisable work, distillable output, isolated parallel edits) while keeping judgment, design, and review of every returned result in the main loop. Skill triggers added at their fan-out moments: `aiw-planning` routes multi-area codebase reconnaissance to parallel read-only search sub-agents; `aiw-ground-truth` exhausts real sources via search sub-agents and web search before falling back to asking the user; `aiw-verification` folds a fresh clean-context sub-agent into its mandatory end-to-end run, on the leading idea that you are the worst verifier of your own change. Every trigger carries the main-loop-review guard inline, so encouragement does not become blind deference. Concrete Claude Code tool names (Explore, general-purpose, worktree isolation, web search) live in `CLAUDE.md` only; the mirrored skills stay capability-framed and identical across `.claude/skills/` and `.agents/skills/`. Design input drawn from the maintainer's knowledge base; the KB itself does not ship. Re-condensed into `lite-monolithic/ai-workflow.md` ([#183]).

## 3.7.3 - 2026-07-13

### Changed

- Trimmed skill-body openings that restated the frontmatter `description` the loader already matches on, so the body starts at what it uniquely adds. `aiw-github` lost its intro line outright (pure restatement of the description's action enumeration, already the section headings below). `aiw-ground-truth`, `aiw-performance-profiling`, and `aiw-security-testing` kept only the part beyond the description (the re-entry trigger, the added scope of sync/async conversion and stated latency requirement plus platform examples, and the "broader than they look" amplification), dropping the trigger-recap framing. `aiw-planning` collapsed its two adjacent orientation sections ("Where This Skill Sits" and "The Full Skill Sequence") into one, keeping the numbered sequence and the defers-to-other-skills principle. No trigger or rule intent was lost. Surfaced by running the `aiw-prompt-smith` skill across the skill set. Applied identically to `.claude/skills/` and `.agents/skills/`; the lite condensation carries no skill intros, so only its `Version:` header is synced ([#180]).

## 3.7.2 - 2026-07-11

### Changed

- Removed the redundant negative-restatement tail sections ("Anti-Patterns", "What Not to Do", "What Not to Include") from seven skills, where each mostly re-stated in "don't" form a rule the body already gives positively. `aiw-planning`, `aiw-failure-analysis`, and `aiw-verification` lost the section outright (every bullet was a restatement). `aiw-testing`, `aiw-performance-profiling`, `aiw-security-testing`, and `aiw-project-context-management` kept their genuinely net-new items, promoted into the body as positive rules: the component under test must actually run (testing); host-independent assertions and non-production input (performance); testing the project's own use of a framework rather than the framework itself (security); and excluding issue/PR references and process documentation (project-context). No rule's intent was lost. Surfaced by running the `aiw-prompt-smith` skill across the skill set. Applied identically to `.claude/skills/` and `.agents/skills/` ([#178]).

## 3.7.1 - 2026-07-10

### Changed

- `aiw-issue-creation`: collapsed the four-item "What the Issue Must Not Contain" enumeration and its rationale note into a single class-level principle folded into the "may contain" path guidance. The prohibitions (reproducing file contents, code snippets, function/line references, prescribing an approach) were four instances of one class the skill's own note already named; they now read as one rule built on the leading word "peg", stated once, so the guidance also covers cases the list did not enumerate. Applied identically to `.claude/skills/` and `.agents/skills/`; the lite condensation already stated the class-level form, so only its `Version:` header is synced ([#175]).

## 3.7.0 - 2026-07-10

### Added

- `aiw-prompt-smith` skill added to `.claude/skills/` and `.agents/skills/`: a meta-authoring skill for writing and repairing prompting artifacts (system prompts, `CLAUDE.md`, `AGENTS.md`/`AGENT.md`, and other skills). It is organised around *altitude* — fixing the class an instance belongs to rather than appending a narrow rule per failure — and covers a write mode and a repair mode over a shared set of principles. It ships in the full profile to all four tools and is pulled by its description rather than wired into the numbered task flow, like `aiw-issue-creation`. The `lite-monolithic` condensation is unchanged in content because prompt-smith is orthogonal to the coding task flow it condenses; only its `Version:` header is synced to the canonical anchor ([#173]).

## 3.6.0 - 2026-06-18

### Added

- `ai-workflow.md`: new `Resource Discipline` section instructing the agent to protect its context window and the human's quota without doing less than the task requires. It establishes a single priority order (minimise total token cost, with correctness as an absolute floor), a general floor rule that efficiency governs how a required step is discharged and never whether, narrow reading qualified by need, and subagent use tied to the sanctioned parallelism/clean-context purposes rather than spawned as a reflex to empty the main context. The companion rationale and misuse analysis are recorded in `design/decisions/context-economics.md` ([#170]).

## 3.5.2 - 2026-06-12

### Fixed

- `lite-monolithic/ai-workflow.md`: closed the remaining content drift against the canonical workflow and skills. The lite condensation had silently fallen behind on a handful of agent-facing rules; the genuine gaps are now inlined: a new "Test Construction" section (write the failing test first for a Fix, propose a broader class-of-bug test and name the coverage gap, do not mock the boundary a Configure/Migrate must exercise, assert on observable behaviour, and the mutation-style spot check that a suite turns red under deliberate breakage); ground-truth provenance metadata; duplicate-issue search before creating a follow-up; the back-up-the-working-tree safeguard before a risky branch transition; adding observability when the runtime path has no output to read; and the post-merge issue comment and checkbox steps ([#114]).

### Added

- `scripts/repo-validation.sh` now fails when `lite-monolithic/ai-workflow.md`'s `Version:` header does not equal the canonical `ai-workflow.md` version. The lite parity rule was documentation-only and drifted unnoticed; this turns a lagging lite version into a loud validation failure so a canonical bump cannot silently leave the lite file unsynced ([#114]).

## 3.5.1 - 2026-06-12

### Fixed

- The update path now removes the superseded un-prefixed skill directories left behind when upgrading an install that predates the `aiw-` skill-name prefix. The prefix rename ([#100], [#105]) and the project-spec to project-context rename ([#99], [#107]) were recorded only under `### Changed`, never as removable paths, so the updater treated the old directories as local additions and kept them next to the current `aiw-*` skills. They are now recorded as `### Removed` paths below, so the existing directory-removal reconciliation in `scripts/update.sh` deletes them while still preserving genuine local additions (skill directories with no current-product counterpart) ([#165]).

### Removed

- `.claude/skills/planning/` — superseded by `aiw-planning` in the `aiw-` prefix rename; left behind on upgrades from pre-prefix installs.
- `.claude/skills/testing/` — superseded by `aiw-testing`.
- `.claude/skills/failure-analysis/` — superseded by `aiw-failure-analysis`.
- `.claude/skills/issue-creation/` — superseded by `aiw-issue-creation`.
- `.claude/skills/project-spec-management/` — superseded by `aiw-project-context-management` (renamed in the project-spec to project-context move).
- `.claude/skills/logging-and-observability/` — content redistributed into `aiw-verification` and `aiw-failure-analysis`; no standalone skill remains.
- `.agents/skills/planning/` — superseded by `aiw-planning`.
- `.agents/skills/testing/` — superseded by `aiw-testing`.
- `.agents/skills/failure-analysis/` — superseded by `aiw-failure-analysis`.
- `.agents/skills/issue-creation/` — superseded by `aiw-issue-creation`.
- `.agents/skills/project-spec-management/` — superseded by `aiw-project-context-management`.
- `.agents/skills/logging-and-observability/` — content redistributed into `aiw-verification` and `aiw-failure-analysis`.

## 3.5.0 - 2026-06-11

### Added

- `ai-workflow.md` and `lite-monolithic/ai-workflow.md`: new "Asking for Guidance" section. Whenever the agent asks the human a question or requests guidance on a decision, it must present it as a short framing paragraph, a list of options each with an explanation, a clear recommendation, and the rationale for that recommendation.

## 3.4.1 - 2026-06-09

### Fixed

- `.ai-policy/scripts/project-validation.sh` now warns loudly when no `./scripts/repo-validation.sh` is wired, instead of silently skipping it. A fresh install previously reported "Validation passed" while running only the policy-layer self-checks — none of the host project's tests, linters, or type checks — implying coverage that was not there. The validator now prints an unmistakable `WARNING` whenever repo-specific checks are absent (and announces them when present), so a fresh install can no longer present a silently-empty green gate. Behaviour is unchanged for repos that have wired their own checks ([#155]).

### Added

- `.ai-policy/scripts/test-project-validation.sh`: sandbox regression test asserting the validator warns and still passes when `./scripts/repo-validation.sh` is absent, and runs it without warning when present.

## 3.4.0 - 2026-06-07

### Changed

- `aiw-issue-creation` skill (both `.agents/skills/` and `.claude/skills/`): issues may now reference relevant files by path to locate a concern, while restating, pasting, or paraphrasing file contents is forbidden. This reconciles the former blanket "no file paths" rule into a single coherent boundary — a bare path locates the concern (allowed); file contents, an implementation approach, or a function/line reference bias the implementing agent (forbidden). Issues may also carry an optional, non-binding list of suggested workflow skills to orient whoever implements them ([#156]).

## 3.3.0 - 2026-06-02

### Removed

- `telemetry/` — the entire local OTEL Collector + Prometheus + Loki + Grafana stack, the five dashboards, the redaction pipeline, and both launchd autostart installers. The OTLP/Prometheus pipeline was silently dropping ~80% of sessions and required a babysitting skill to keep alive.
- `evals/` — the baseline evaluation harness. The statistical A/B apparatus (pass^k, McNemar, the n=20 readiness gate) could not produce trustworthy verdicts from a single developer's sparse, cross-repo data.
- `scripts/run-baseline.sh` — baseline harness runner.
- `scripts/compare-versions.py` — pass^k / McNemar comparison.
- `scripts/eval-preflight.sh` — between-review readiness gate.
- `.agents/skills/aiw-evaluation/` — review-readiness skill.
- `.claude/skills/aiw-evaluation/` — review-readiness skill.
- `.agents/skills/aiw-telemetry-setup/` — telemetry enablement skill.
- `.claude/skills/aiw-telemetry-setup/` — telemetry enablement skill.
- `design/decisions/evaluation.md` — evaluation gate rationale.
- `docs/telemetry-setup.md` — telemetry setup guide.
- `docs/telemetry-schema.md` — per-session JSON contract.
- `docs/spikes/d0-sandbox-otel.md` — sandbox OTEL spike.
- `.envrc.example` — telemetry env template.
- `.ai-policy/scripts/update-session-tags.sh` — session-tag writer.

### Added

- `observation/`: a local, single-developer session-observation tool that reads Claude Code transcripts already on disk into a JSONL Session Store and a self-contained static HTML dashboard. Descriptive only, no Docker, no server, nothing running in the background. Captures token usage, estimated cost, tool calls, skill activations, session length, and user turns per session across all repos.
- Global capture installed by `observation/install-observation.sh`: a defensive SessionStart Manifest hook (records `workflow_version` per session) and a `/rate` skill (records a 1-4 quality Rating). Capture is per-developer and global; only the reader and dashboard live in this repo.
- `docs/adr/0001` and `docs/adr/0002` recording the move from statistical comparison to descriptive observation and the global-not-per-repo capture decision; `CONTEXT.md` glossary for the observation domain.

### Changed

- `project-context.md` rewritten to describe the observation tool and corrected skill inventory; `Version:` header bumped to `1.12.0`.
- `scripts/repo-validation.sh` now validates `observation/` (shell syntax, `py_compile`, the parser regression test, JSONL fixture validity) instead of the removed telemetry and harness surface.
- `README.md` and `design/README.md` updated to drop the removed telemetry and evaluation surface.

## 3.2.1 - 2026-05-29

### Fixed

- Shortened the frontmatter `description` of five skills (`aiw-planning`, `aiw-ground-truth`, `aiw-testing`, `aiw-verification`, `aiw-failure-analysis`) in both `.agents/skills/` and `.claude/skills/` to under 1024 characters. OpenAI Codex enforces a 1024-character maximum on skill descriptions and was silently skipping these five at load time, leaving Codex users running the workflow without its core planning, ground-truth, testing, verification, and failure-analysis disciplines. Intent and triggering content are preserved; the repo's own authoring rule (`design/decisions/authoring.md`) already mandated the 1024-character limit ([#152]).

## 3.2.0 - 2026-05-28

### Added

- `scripts/eval-preflight.sh` Condition 5: `.envrc` `OTEL_RESOURCE_ATTRIBUTES` must match the values recomputed from current ruleset files. Catches the recurring tagging-staleness class where a workflow bump or rule edit was never propagated to `.envrc`, so the current session's data was being emitted under the wrong tag.
- `scripts/eval-preflight.sh` Condition 6: the baseline harness must be able to resolve `workflow_version` and `ruleset_hash` at import time. Catches code-side breakage in `evals/harness/context.py` before the next review walks into it.
- `design/decisions/evaluation.md` minimum-data gate updated to document Conditions 5 and 6.

### Fixed

- `evals/harness/context.py` was reading `ruleset_hash` from `.claude/settings.json`'s `env` block, which the telemetry policy (`aiw-telemetry-setup/SKILL.md`) explicitly forbids and `update-session-tags.sh` never writes there. The baseline harness raised `RuntimeError` on every invocation. Now reads from `.envrc`, which is the policy-mandated source.

## 3.1.0 - 2026-05-28

### Added

- `aiw-evaluation` skill in both `.agents/skills/` and `.claude/skills/`: enforces the between-review readiness gate before the periodic workflow review process can produce proposals. Reads `telemetry/eval-readiness.json` (produced by `scripts/eval-preflight.sh`), refuses to run the review past a red gate, and writes a thin-data report under `observations/workflow-reviews/<date>.md` instead. Hands off to `design/decisions/evaluation.md` only when the preflight returns exit 0 ([#145]).

### Changed

- `project-context.md` Project Structure section lists `aiw-evaluation`; `Version:` header bumped to `1.10.0` ([#145]).

## 3.0.0 - 2026-05-28

Major redesign of the workflow structure. The 14-step numbered workflow plus reference sections in `ai-workflow.md` is replaced by a leaner four-section structure (First Principles, Task Flow, Boundary Rules, The Human is Responsible For) that delegates enforcement to a refactored skill set. Three new core skills own concerns previously fused into a single workflow document.

### Added

- `aiw-verification` skill in both `.agents/skills/` and `.claude/skills/`: owns the required justification step before any "done" claim, the evidence hierarchy from static checks through end-to-end runs on real artifacts, the rules for when end-to-end execution is mandatory, modality-aware verification requirements, and the scoping step that names what was not checked.
- `aiw-ground-truth` skill in both directories: establishes where trusted inputs and expected outputs come from during coding tasks. Owns the canonical task modality decision procedure (New, Feature, Fix, Refactor, Improve, Investigate, Migrate, Configure, Delete) shared across `aiw-planning`, `aiw-testing`, and `aiw-verification`.
- `aiw-github` skill in both directories: rules for every GitHub and git history action during a task, including branch safety, rebase discipline, and the rule that commit, push, and PR creation are separate human-approved actions.
- `ai-workflow.md` Task Flow section: six high-level steps that delegate enforcement to the skill set at each step.
- `ai-workflow.md` Non-Functional Dimensions section: conditional loading triggers for `aiw-performance-profiling` and `aiw-security-testing`.
- `ai-workflow.md` Reactive Rules section: explicit override stating that `aiw-failure-analysis` runs when a "done" claim is contradicted, before any fix is proposed; this rule overrides the rest of the workflow when triggered.
- Entry-point files (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `.github/copilot-instructions.md`) now require the agent to confirm reading both `ai-workflow.md` and `project-context.md` and being able to invoke the `aiw-*` project skills before responding to the first task message.
- `observations/workflow-reviews/2026-05-28.md`: second worked-example execution of the periodic review process; demonstrates the gate refusing on structural data thinness rather than just sample-size thinness.

### Changed

- `ai-workflow.md` restructured around four sections (First Principles, Task Flow, Boundary Rules, The Human is Responsible For) plus a Reactive Rules override and a Non-Functional Dimensions loader. Replaces the prior 14-step numbered workflow plus reference-section structure.
- `aiw-planning` skill rewritten to own the pre-planning codebase baseline checks (smoke tests, global suite, test readiness, bounded-change confirmation), the task modality classification step that hooks into `aiw-ground-truth`, oracle naming, assumption classification (issue-sourced vs codebase-confirmed), higher-risk flagging, and verification-approach expectations.
- `aiw-testing` skill rewritten to focus on test mechanics, test-level selection, modality-specific testing emphasis (cross-referenced into `aiw-ground-truth`), the anti-patterns that produce misleading green bars, and the hygiene rules that keep a test suite a reliable signal. Ground-truth concerns move to `aiw-ground-truth`; verification-sufficiency concerns move to `aiw-verification`.
- `aiw-failure-analysis` skill rewritten to own the structured pause after a contradicted "done" claim, the audit of the three core skills (`aiw-ground-truth`, `aiw-testing`, `aiw-verification`) to locate where the gap opened, the hypothesis-and-evidence loop that replaces speculative fixing, the convergence check for when repeated fixes are not working, and plan-level flaw detection.
- `aiw-performance-profiling` and `aiw-security-testing` skills retained with light edits to align with the new section structure.

### Removed

- `.agents/skills/aiw-logging-and-observability/` — content redistributed into `aiw-verification` (runtime-output reading as evidence) and `aiw-failure-analysis` (diagnostic logging during investigation). No standalone observability skill remains; the obligations are owned by the verification and failure-analysis skills that consume them.
- `.claude/skills/aiw-logging-and-observability/` — content redistributed into `aiw-verification` and `aiw-failure-analysis`.

## 2.16.0 - 2026-04-26

### Added

- `aiw-security-testing` skill in both `.agents/skills/` and `.claude/skills/`: automated security testing rules for changes that touch authentication, authorisation, untrusted input, file-path or shell-command construction, secret handling, external API consumers, or data-access boundaries. Names the trigger surface explicitly and prescribes negative-path coverage, boundary testing, threat-model-aligned assertions, attack-corpus testing for path and command construction, parser/escaper round-trip testing, fixture-secret hygiene, redaction-boundary assertions for log leak coverage, bypass-path testing for trusted-caller exemptions, a feasibility-fallback rule that forbids silent reversion to manual, and a rule against weakening failing security tests without investigation. Motivated by issue #129: security coverage was previously a single negative-path bullet inside `aiw-testing`, which is too narrow for projects with real security surface ([#129]).
- `Security Testing` loader section in `ai-workflow.md`: names the trigger conditions under which `aiw-security-testing` must be loaded, including the catch-all for novel trust boundaries introduced during implementation ([#129]).

### Changed

- `aiw-testing` skill in both skill directories now cross-references `aiw-security-testing` from its `Related Workflow Sections` block and from its `Non-Functional Coverage` security paragraph; the existing one-line negative-path summary remains in place as a minimum bar so `aiw-testing` is still useful when read on its own ([#129]).
- `design/decisions/ai-workflow-line-by-line.md` gains a `### Security Testing` block with rationale entries for each new line in the loader, mirroring the structure used for `Performance and UI-State Profiling` ([#129]).
- `project-context.md` Project Structure section lists `aiw-security-testing`; `Version:` header bumped to `1.8.0` ([#129]).

## 2.15.0 - 2026-04-22

### Changed

- `aiw-telemetry-setup` skill in both `.agents/skills/` and `.claude/skills/` rewritten so that invoking it is the only user-facing action required to turn on telemetry in a target repository. Phase 1 now catches poisoned identity (an `OTEL_RESOURCE_ATTRIBUTES` whose `workflow_repo` does not match the target directory basename, or `workflow_repo=ai-coding-workflow` outside the upstream repo), missing exporters (`OTEL_LOGS_EXPORTER` or `OTEL_METRICS_EXPORTER` absent while telemetry is enabled), protocol/endpoint mismatch, stale identity in tracked `.claude/settings.json`, and local-stack reachability for Prometheus and Loki. Phase 2 always writes both exporters and always bases `workflow_repo` on the target directory. Phase 3 writes to gitignored `.envrc` (direnv path) or `.claude/settings.local.json` (IDE path), never to tracked `.claude/settings.json`. Phase 4 gains a fourth probe layer that emits a synthetic OTLP counter and verifies round-trip via Prometheus, so a configuration that passes but emits no metrics can no longer be mistaken for success ([#136]).
- `.claude/settings.json` no longer carries `env.OTEL_RESOURCE_ATTRIBUTES`. Telemetry identity moves to gitignored `.envrc`, so copying this repository's files into a target repository cannot silently propagate `workflow_repo=ai-coding-workflow` into that target ([#136]).
- `.ai-policy/scripts/update-session-tags.sh` retargets to `.envrc` and inserts/updates a sentinel-delimited managed block idempotently. The `--check` drift mode is removed because there is no longer a tracked file to drift. The script self-scopes to the `ai-coding-workflow` repository by directory-basename check and exits 0 in any other repo ([#136]).
- `README.md` promotes `aiw-telemetry-setup` from an "Optional" extra to the standard telemetry install step for Claude Code. The "Session Telemetry" reference section is rewritten to reflect `.envrc`-hosted identity and the removal of the pre-commit drift check ([#136]).
- `docs/telemetry-setup.md` restructured so the target-repo path points at the skill and the `ai-coding-workflow` path points at `.envrc.example`; both list `OTEL_METRICS_EXPORTER=otlp` and `OTEL_LOGS_EXPORTER=otlp` as required-together ([#136]).
- `.envrc.example` now declares `OTEL_RESOURCE_ATTRIBUTES` alongside the exporter variables so enabling telemetry in this repo sets identity in one place ([#136]).
- `.envrc.example`, the `aiw-telemetry-setup` skill's required change set, README, and `docs/telemetry-setup.md` now require `OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE=cumulative`. Claude Code defaults to delta temporality, but the shipped `prometheusremotewrite` exporter requires cumulative — without the override, real Claude Code sessions emit logs to Loki but metrics silently fail to reach Prometheus, leaving the Session Overview, Tool Usage, and Version Comparison dashboards empty. Discovered while post-implementation-verifying that real telemetry (not just the synthetic probe) was reaching both backends ([#136]).

### Removed

- `.ai-policy/hooks/check-session-tags.sh` — pre-commit hook (and its invocation from `.githooks/pre-commit`). The drift it caught was drift in a tracked file; now that identity is no longer tracked, the drift class does not exist ([#136]).
- `.ai-policy/scripts/test-session-tags-hook.sh` — covered the deleted hook ([#136]).
- `.ai-policy/scripts/project-validation.sh` — removed the session-tags test gating from it ([#136]).

## 2.14.0 - 2026-04-20

### Changed

- `ai-workflow.md` Step 9 header reframed from "fix and revalidate" to "check [Failure Analysis Mode] before proposing a fix" so the trigger check runs ahead of the fix; the bullet count drops from four to three ([#98]).
- `ai-workflow.md` Failure Analysis Mode section rewritten to name the dominant trigger inline (user says behaviour is still broken, a fix didn't help, or what they see contradicts what validation reported), retain the manual-verification and runtime-contradiction triggers, and add an explicit "if uncertain, enter" line; total length held to five short sentences ([#98]).
- `aiw-failure-analysis` skill in both `.agents/skills/` and `.claude/skills/` updated: the frontmatter description now names concrete user phrases ("still broken", "still doesn't work", "didn't help", "the bug remains", "not working", "doing the wrong thing") to raise Claude Code auto-surface salience, and the em-dash construction is removed. The skill body is unchanged; triggers live once, in the description, and the body describes the process after entry ([#98]).
- `lite-monolithic/ai-workflow.md` mirrors the Step 9 reframe and the leaner Failure Analysis Mode wording inline; `Version:` header bumped to `2.14.0` ([#98]).

## 2.13.0 - 2026-04-19

### Changed

- `.ai-policy/scripts/project-validation.sh` is now portable across repos. It validates only the policy layer itself (`bash -n` on `.ai-policy/scripts/`, `.ai-policy/hooks/`, and `.githooks/`) and then runs each `test-*.sh` under `.ai-policy/scripts/` whose matching agent entry point is installed: `test-claude-code-enforcement.sh` and `test-session-tags-hook.sh` require `./.claude/`, `test-codex-enforcement.sh` requires `./.codex/`, `test-gemini-enforcement.sh` requires `./.gemini/`, `test-vscode-copilot-enforcement.sh` requires `./.github/hooks/`; `test-changelog-hook.sh` and `test-pre-push-hook.sh` always run. If `./scripts/repo-validation.sh` exists and is executable, it runs at the end. Fresh target-repo installs following the README no longer fail validation on missing paths, and per-tool installs (Claude-Code-only, Codex-only, etc.) are now supported out of the box without editing any shipped file ([#131]).

### Added

- `scripts/repo-validation.sh` at the repo root carries this repo's repo-specific checks (telemetry YAML/JSON syntax, baseline-harness Python `py_compile`, `bash -n` on `telemetry/*.sh` and `scripts/run-baseline.sh`, `docker compose config -q`). The file is not part of the shipped policy layer; target repos supply their own `scripts/repo-validation.sh` to declare their tests, linters, or type checks. The shipped `project-validation.sh` invokes it automatically when present ([#131]).
- README `Post-install setup` now documents `scripts/repo-validation.sh` as the per-repo extension point and describes the agent-gated skipping behaviour of the enforcement tests ([#131]).

## 2.12.0 - 2026-04-19

### Added

- `aiw-performance-profiling` skill in both `.agents/skills/` and `.claude/skills/` — automated performance and UI-state-transition coverage rules. Lists the trigger conditions (UI state transitions, reactive rerenders, caching, memoisation, debouncing, manual state resets, heavy data loops, sync/async path swaps) and prescribes baseline capture, tolerance-anchored latency assertions, multi-run stable-statistic benchmarks, isolated timed sections, UI transition outcome plus latency assertions, caching-workaround regression tests, a feasibility-fallback rule that forbids silent reversion to manual, and a rule against weakening failing thresholds without investigation ([#127]).
- `Non-Functional Test Coverage` reference section in `ai-workflow.md` — requires the agent to attempt automated coverage for UI state transitions, execution latency, and security-relevant behaviour before suggesting manual verification, and to state in writing when automation is not feasible. Motivated by Entry 21 in `observed-ai-failings.md`, where the agent passed functional tests while shipping severe UI stuttering and latency regressions in FCP Auto-Editor ([#127]).
- `Performance and UI-State Profiling` loader section in `ai-workflow.md` — names the conditions under which `aiw-performance-profiling` must be loaded ([#127]).

### Changed

- `Manual Verification Requirements` in `ai-workflow.md` tightened — manual checks must cite the non-functional coverage section before being proposed, and the "automated tests can verify" exclusion is rephrased to target behaviour rather than checks ([#127]).
- Step 7 in `ai-workflow.md` now points at `Non-Functional Test Coverage` and restricts manual checks to what automation cannot cover ([#127]).
- `aiw-testing` skill in both skill directories gained a `Non-Functional Coverage` subsection covering the three categories, a pointer to `aiw-performance-profiling`, a security negative-path rule, and the feasibility-fallback rule ([#127]).
- `lite-monolithic/ai-workflow.md` mirrors the Non-Functional Test Coverage rules inline and carries `Version: 2.12.0`; the file had drifted from canonical since `2.8.0` and this change realigns it only for the non-functional coverage rule set, not for changes introduced between `2.9.0` and `2.11.0` ([#127]).
- `project-context.md` Project Structure section lists `aiw-performance-profiling`; `Version:` header bumped to `1.5.0` ([#127]).

## 2.11.0 - 2026-04-19

### Added

- `aiw-telemetry-setup` skill in both `.agents/skills/` and `.claude/skills/` — guided, mostly-automated process for enabling Claude Code session telemetry in any repository and verifying end-to-end that tagged data reaches the local telemetry store before reporting success. The skill automates pre-flight detection (collector reachability, direnv presence, launch context, existing configuration) and the round-trip probe (collector reachability, shell-env propagation, synthetic OTLP log carrying a fresh UUID matched back in Loki), presents a single consolidated change set for user approval, and never enables telemetry as a default side effect. Motivated by a silent non-emission failure observed during acceptance testing of #101 on 2026-04-19, where an IDE-launched Claude Code session in this repo emitted nothing because `.envrc` did not propagate through the VS Code launch path ([#124]).

### Changed

- `project-context.md` Project Structure section lists `aiw-telemetry-setup` in the enumerated skill set; `Version:` header bumped to `1.4.0` ([#124]).
- `.ai-policy/scripts/update-session-tags.sh` self-scopes to the `ai-coding-workflow` upstream repository. When the current `env.OTEL_RESOURCE_ATTRIBUTES` does not declare `workflow_repo=ai-coding-workflow`, both `--check` and write modes exit 0 without reading, writing, or drift-checking. Downstream repositories that copy `.ai-policy/` wholesale per the install instructions no longer have their skill-written repo-distinguishing tag strings overwritten or commits blocked by the session-tags hook. Covered by three new cases in `.ai-policy/scripts/test-session-tags-hook.sh` ([#124]).

## 2.10.0 - 2026-04-19

### Added

- `workflow-review.md` at repo root — calendar-driven periodic review process executed outside the per-task workflow. Defines a minimum-data gate (≥ 2 versions of baseline data, ≥ 20 real Claude Code sessions per version, paired task coverage, consistent ruleset hash within each version), the inputs read (baseline JSONs, Loki session logs, Prometheus aggregates, sampled transcripts, `observed-ai-failings.md`), the analyses run (`scripts/compare-versions.py` for pass^k / McNemar / metric deltas, event-cluster scans on `tool_decision` and `fix_cycles`, LLM-as-judge on transcripts with required snippet citations), the proposal output format with five classifications (`hook`, `skill`, `rule`, `step`, `multi`), the disqualifying conditions (single-session evidence, sub-gate quantitative data, no specific surface, uncited LLM-judge claims, vague proposed change, missing rollback plan), and the approval workflow that funnels accepted proposals into `aiw-issue-creation` ([#113]).
- `docs/workflow-review-example-2026-04-19.md` — first worked example produced under the periodic review process; demonstrates the gate refusing on quantitative thinness (only `2.9.0` mock-agent baseline data on disk, zero captured Claude Code sessions) and includes one illustrative qualitative-only proposal that would itself be rejected under the disqualifying conditions ([#113]).

### Changed

- `project-context.md` Scope and Project Structure sections updated to list the new periodic review process and worked example; `Version:` header bumped to `1.3.0` ([#113]).
- `README.md` Maintenance documents section updated with a one-line pointer to `workflow-review.md` and the first worked example ([#113]).

## 2.9.0 - 2026-04-19

### Added

- `evals/` directory — baseline task harness (Sub-issue D) that runs frozen coding tasks and writes per-session JSONs matching `docs/telemetry-schema.md` ([#112]).
- `evals/harness/` — runner, JSON writer, workflow-version / ruleset-hash reader, pytest-based grader, and two agents: a host-side `mock` (copies a reference `solution/` into the workspace to prove the pipeline end-to-end) and `claude-code` (launches `claude -p` headlessly and parses `stream-json` for tokens, cost, tool calls, and session id; parser verified against a real t-001 run producing `input=8 output=301 cache_read=53401 cache_creation=27029 cost=$0.20 tool_use=[Read, Edit]`) ([#112]).
- `evals/harness/Dockerfile` and `evals/harness/compose.yaml` — sandbox image with the Claude Code CLI and pytest; reuses the D0 `host.docker.internal:host-gateway` bridge so OTEL traffic from inside the sandbox reaches the host collector ([#112]).
- `evals/tasks/` — three initial tasks drawn from `observed-ai-failings.md` patterns: `t-001-add-sum-function`, `t-002-fix-off-by-one`, `t-003-rename-function`, each with `spec.md`, `starter/`, `solution/`, and a hidden pytest `grader/` ([#112]).
- `scripts/run-baseline.sh` — creates `evals/.venv`, installs requirements, and runs one or more tasks × repeats; writes results to `telemetry/data/baseline/<version>/<ruleset_hash>/<task>/<run>.json` ([#112]).
- `scripts/compare-versions.py` — loads two versions' results, reports per-task and aggregate pass^k, runs McNemar's test on paired pass/fail outcomes (via `scipy.stats.binomtest` with an exact-binomial fallback), and prints mean/median deltas on duration, cost, tokens, and fix cycles ([#112]).
- `project-validation.sh` now `bash -n`s `scripts/run-baseline.sh` and `py_compile`s everything under `evals/harness/`, `evals/tasks/`, `evals/spikes/`, and `scripts/` ([#112]).
- Root `.gitignore` blocks `evals/.venv/` and Python caches ([#112]).

### Changed

- `docs/telemetry-schema.md` promoted from draft v0.1 to v0.2; `fix_cycles`, `checkpoint_reached`, `plan_accepted_first_pass`, and `tests.pre_baseline_passed` are now explicitly optional (nullable) in the v0.2 harness; shape is otherwise unchanged ([#112]).
- `project-context.md` Architecture Summary and Project Structure updated: this repo now ships runtime Python code under `evals/` and `scripts/` alongside the documentation and telemetry layers ([#112]).

## 2.8.0 - 2026-04-19

### Added

- `telemetry/` directory with a local OpenTelemetry Collector + Prometheus + Loki + Grafana stack (`docker-compose.yml`, per-service configs, provisioning, and four dashboards: session overview, tool usage, fix cycles, version comparison) for visualising Claude Code session telemetry emitted under the tags added in 2.7.0 ([#110]).
- `telemetry/otel-collector-config.yaml` redaction pipeline: strips `user.email`/`user.account_uuid`/`user.account_id`, hashes `user.id`/`organization.id`, scrubs emails/home paths/API-key patterns from log bodies, and truncates log attributes to 4096 chars ([#110]).
- `telemetry/up.sh`, `telemetry/down.sh` convenience wrappers and `telemetry/.gitignore` blocking captured data from the repo ([#110]).
- `docs/telemetry-setup.md` maintainer-facing setup, redaction, and troubleshooting guide ([#110]).
- `docs/telemetry-schema.md` draft v0.1 of the baseline-harness per-session JSON contract consumed by Sub-issue D (#112) ([#110]).
- `project-validation.sh` now syntax-checks `telemetry/*.sh`, telemetry YAML configs (when `python3` + `pyyaml` are present), Grafana dashboard JSON, and runs `docker compose config -q` when Docker is installed ([#110]).

### Changed

- README Session Telemetry section now links to `docs/telemetry-setup.md` and documents `./telemetry/up.sh` / `./telemetry/down.sh` ([#110]).
- `project-context.md` Architecture Summary updated to reflect the optional telemetry runtime layer; Key Dependencies document `docker` + `python3` + `pyyaml` as optional ([#110]).

## 2.7.1 - 2026-04-19

### Fixed

- Pre-push hook and agent PreToolUse hooks no longer block tag pushes from protected branches; `git push <tag>`, `git push --tags`, and MCP `create_ref` for `refs/tags/*` now succeed from `main` while branch pushes remain blocked ([#104]).

### Added

- `.ai-policy/scripts/test-pre-push-hook.sh` covering tag-vs-branch discrimination in the git-level pre-push hook, wired into `project-validation.sh` ([#104]).

## 2.7.0 - 2026-04-19

### Added

- `.ai-policy/scripts/update-session-tags.sh` computing `workflow_version` and an 8-hex `ruleset_hash` across rule-defining files and writing them into `.claude/settings.json`'s `env.OTEL_RESOURCE_ATTRIBUTES` ([#109]).
- `.ai-policy/hooks/check-session-tags.sh` pre-commit check that blocks commits when the tag fragment drifts from the current ruleset ([#109]).
- `.ai-policy/scripts/test-session-tags-hook.sh` enforcement test, wired into `project-validation.sh` ([#109]).
- README section describing the three maintainer-side telemetry shell variables and the OTEL temporality gotcha ([#109]).

### Changed

- `.claude/settings.json` carries a committed `env.OTEL_RESOURCE_ATTRIBUTES` value so Claude Code sessions emit tagged telemetry when the maintainer enables it.

## 2.6.0 - 2026-04-19

### Added

- `CHANGELOG.md` at repo root with backfilled entries for 2.0.0 through 2.5.1.
- `.ai-policy/hooks/check-changelog.sh` pre-push hook rejecting version bumps without a matching changelog entry.
- `.ai-policy/scripts/test-changelog-hook.sh` enforcement test, wired into `project-validation.sh`.

### Changed

- `ai-workflow-design-decisions/context-budget-and-maintenance.md` names `ai-workflow.md`'s `Version:` header as the canonical version source and requires a changelog entry for every bump.
- `lite-monolithic/ai-workflow.md` version header aligned to the canonical version.

## 2.5.1 - 2026-04-19

### Changed

- Renamed `project-spec` to `project-context` across workflow, skills, and agent entry points ([#99], [#107]).

## 2.5.0 - 2026-04-18

### Changed

- Namespaced core workflow skills with the `aiw-` prefix to avoid collisions with project-specific or third-party skills ([#100], [#105]).

## 2.4.0 - 2026-04-18

### Added

- `project-spec-management` skill, replacing the static `project-spec-template.md` ([#103]).

## 2.3.0 - 2026-04-13

### Changed

- Condensed the Validation Requirements, GitHub Workflow, and Boundary Rules sections ([#87], [#88]).

## 2.2.0 - 2026-04-13

### Added

- Test readiness checks in Step 1, feedback loop rules, and the `testing` skill ([#85], [#86]).

## 2.1.0 - 2026-04-13

### Added

- Explicit pre-PR readiness check as Step 11 ([#81], [#83]).

## 2.0.1 - 2026-04-13

### Fixed

- Audit-driven quick fixes across workflow wording and consistency ([#78], [#82]).

## 2.0.0 - 2026-04-12

### Changed

- Rewrote `ai-workflow.md` for writing quality, rule placement, and structural cleanup ([#77]).

[#77]: https://github.com/philippe-ths/ai-coding-workflow/pull/77
[#78]: https://github.com/philippe-ths/ai-coding-workflow/issues/78
[#81]: https://github.com/philippe-ths/ai-coding-workflow/issues/81
[#82]: https://github.com/philippe-ths/ai-coding-workflow/pull/82
[#83]: https://github.com/philippe-ths/ai-coding-workflow/pull/83
[#85]: https://github.com/philippe-ths/ai-coding-workflow/issues/85
[#86]: https://github.com/philippe-ths/ai-coding-workflow/pull/86
[#87]: https://github.com/philippe-ths/ai-coding-workflow/issues/87
[#88]: https://github.com/philippe-ths/ai-coding-workflow/pull/88
[#99]: https://github.com/philippe-ths/ai-coding-workflow/issues/99
[#100]: https://github.com/philippe-ths/ai-coding-workflow/issues/100
[#103]: https://github.com/philippe-ths/ai-coding-workflow/pull/103
[#105]: https://github.com/philippe-ths/ai-coding-workflow/pull/105
[#107]: https://github.com/philippe-ths/ai-coding-workflow/pull/107
[#104]: https://github.com/philippe-ths/ai-coding-workflow/issues/104
[#109]: https://github.com/philippe-ths/ai-coding-workflow/issues/109
[#110]: https://github.com/philippe-ths/ai-coding-workflow/issues/110
[#156]: https://github.com/philippe-ths/ai-coding-workflow/issues/156
[#155]: https://github.com/philippe-ths/ai-coding-workflow/issues/155
[#99]: https://github.com/philippe-ths/ai-coding-workflow/issues/99
[#165]: https://github.com/philippe-ths/ai-coding-workflow/issues/165
[#166]: https://github.com/philippe-ths/ai-coding-workflow/issues/166
[#114]: https://github.com/philippe-ths/ai-coding-workflow/issues/114
[#170]: https://github.com/philippe-ths/ai-coding-workflow/issues/170
[#173]: https://github.com/philippe-ths/ai-coding-workflow/issues/173
[#175]: https://github.com/philippe-ths/ai-coding-workflow/issues/175
[#178]: https://github.com/philippe-ths/ai-coding-workflow/issues/178
[#180]: https://github.com/philippe-ths/ai-coding-workflow/issues/180
[#183]: https://github.com/philippe-ths/ai-coding-workflow/issues/183
[#185]: https://github.com/philippe-ths/ai-coding-workflow/issues/185
[#187]: https://github.com/philippe-ths/ai-coding-workflow/issues/187
[#189]: https://github.com/philippe-ths/ai-coding-workflow/issues/189
[#191]: https://github.com/philippe-ths/ai-coding-workflow/issues/191
[#193]: https://github.com/philippe-ths/ai-coding-workflow/issues/193
[#194]: https://github.com/philippe-ths/ai-coding-workflow/pull/194
[#195]: https://github.com/philippe-ths/ai-coding-workflow/issues/195
[#197]: https://github.com/philippe-ths/ai-coding-workflow/issues/197
[#177]: https://github.com/philippe-ths/ai-coding-workflow/issues/177
[#200]: https://github.com/philippe-ths/ai-coding-workflow/issues/200
[#202]: https://github.com/philippe-ths/ai-coding-workflow/issues/202
[#143]: https://github.com/philippe-ths/ai-coding-workflow/issues/143
[#145]: https://github.com/philippe-ths/ai-coding-workflow/issues/145
[#204]: https://github.com/philippe-ths/ai-coding-workflow/issues/204
[#205]: https://github.com/philippe-ths/ai-coding-workflow/issues/205
[#212]: https://github.com/philippe-ths/ai-coding-workflow/issues/212
[#211]: https://github.com/philippe-ths/ai-coding-workflow/issues/211
[#213]: https://github.com/philippe-ths/ai-coding-workflow/issues/213
[#214]: https://github.com/philippe-ths/ai-coding-workflow/issues/214
[#208]: https://github.com/philippe-ths/ai-coding-workflow/issues/208
[#209]: https://github.com/philippe-ths/ai-coding-workflow/issues/209
[#224]: https://github.com/philippe-ths/ai-coding-workflow/issues/224
[#210]: https://github.com/philippe-ths/ai-coding-workflow/issues/210
[#235]: https://github.com/philippe-ths/ai-coding-workflow/issues/235
[#237]: https://github.com/philippe-ths/ai-coding-workflow/issues/237
[#216]: https://github.com/philippe-ths/ai-coding-workflow/issues/216
[#239]: https://github.com/philippe-ths/ai-coding-workflow/issues/239
[#244]: https://github.com/philippe-ths/ai-coding-workflow/issues/244
[#241]: https://github.com/philippe-ths/ai-coding-workflow/issues/241
[#250]: https://github.com/philippe-ths/ai-coding-workflow/issues/250
[#253]: https://github.com/philippe-ths/ai-coding-workflow/issues/253
[#257]: https://github.com/philippe-ths/ai-coding-workflow/issues/257
[#260]: https://github.com/philippe-ths/ai-coding-workflow/issues/260
[#265]: https://github.com/philippe-ths/ai-coding-workflow/issues/265
[#271]: https://github.com/philippe-ths/ai-coding-workflow/issues/271
[#264]: https://github.com/philippe-ths/ai-coding-workflow/issues/264
[#282]: https://github.com/philippe-ths/ai-coding-workflow/issues/282
[#283]: https://github.com/philippe-ths/ai-coding-workflow/issues/283
[#279]: https://github.com/philippe-ths/ai-coding-workflow/issues/279
[#272]: https://github.com/philippe-ths/ai-coding-workflow/issues/272
[#270]: https://github.com/philippe-ths/ai-coding-workflow/issues/270
[#269]: https://github.com/philippe-ths/ai-coding-workflow/issues/269
[#285]: https://github.com/philippe-ths/ai-coding-workflow/issues/285
[#286]: https://github.com/philippe-ths/ai-coding-workflow/issues/286
[#290]: https://github.com/philippe-ths/ai-coding-workflow/issues/290
[#293]: https://github.com/philippe-ths/ai-coding-workflow/issues/293
[#295]: https://github.com/philippe-ths/ai-coding-workflow/issues/295
[#296]: https://github.com/philippe-ths/ai-coding-workflow/issues/296
[#299]: https://github.com/philippe-ths/ai-coding-workflow/issues/299
[#300]: https://github.com/philippe-ths/ai-coding-workflow/issues/300
[#289]: https://github.com/philippe-ths/ai-coding-workflow/issues/289
[#307]: https://github.com/philippe-ths/ai-coding-workflow/issues/307
[#306]: https://github.com/philippe-ths/ai-coding-workflow/issues/306
[#312]: https://github.com/philippe-ths/ai-coding-workflow/issues/312
[#313]: https://github.com/philippe-ths/ai-coding-workflow/issues/313
[#234]: https://github.com/philippe-ths/ai-coding-workflow/issues/234
[#258]: https://github.com/philippe-ths/ai-coding-workflow/issues/258
[#262]: https://github.com/philippe-ths/ai-coding-workflow/issues/262
[#326]: https://github.com/philippe-ths/ai-coding-workflow/issues/326
[#323]: https://github.com/philippe-ths/ai-coding-workflow/issues/323
[#327]: https://github.com/philippe-ths/ai-coding-workflow/issues/327
[#333]: https://github.com/philippe-ths/ai-coding-workflow/issues/333
[#328]: https://github.com/philippe-ths/ai-coding-workflow/issues/328
[#337]: https://github.com/philippe-ths/ai-coding-workflow/issues/337
[#233]: https://github.com/philippe-ths/ai-coding-workflow/issues/233
[#283]: https://github.com/philippe-ths/ai-coding-workflow/issues/283
[#317]: https://github.com/philippe-ths/ai-coding-workflow/issues/317
[#324]: https://github.com/philippe-ths/ai-coding-workflow/issues/324
[#352]: https://github.com/philippe-ths/ai-coding-workflow/issues/352
[#366]: https://github.com/philippe-ths/ai-coding-workflow/issues/366
[#374]: https://github.com/philippe-ths/ai-coding-workflow/issues/374
[#375]: https://github.com/philippe-ths/ai-coding-workflow/issues/375
[#376]: https://github.com/philippe-ths/ai-coding-workflow/issues/376
[#382]: https://github.com/philippe-ths/ai-coding-workflow/issues/382
[#384]: https://github.com/philippe-ths/ai-coding-workflow/issues/384
[#390]: https://github.com/philippe-ths/ai-coding-workflow/issues/390
[#385]: https://github.com/philippe-ths/ai-coding-workflow/issues/385
[#391]: https://github.com/philippe-ths/ai-coding-workflow/issues/391
[#364]: https://github.com/philippe-ths/ai-coding-workflow/issues/364
[#340]: https://github.com/philippe-ths/ai-coding-workflow/issues/340
[#341]: https://github.com/philippe-ths/ai-coding-workflow/issues/341
[#251]: https://github.com/philippe-ths/ai-coding-workflow/issues/251
[#402]: https://github.com/philippe-ths/ai-coding-workflow/issues/402
[#371]: https://github.com/philippe-ths/ai-coding-workflow/issues/371
[#370]: https://github.com/philippe-ths/ai-coding-workflow/issues/370
[#419]: https://github.com/philippe-ths/ai-coding-workflow/issues/419
[#424]: https://github.com/philippe-ths/ai-coding-workflow/issues/424
[#430]: https://github.com/philippe-ths/ai-coding-workflow/issues/430
[#433]: https://github.com/philippe-ths/ai-coding-workflow/issues/433
[#405]: https://github.com/philippe-ths/ai-coding-workflow/issues/405
[#413]: https://github.com/philippe-ths/ai-coding-workflow/issues/413
[#415]: https://github.com/philippe-ths/ai-coding-workflow/issues/415
[#416]: https://github.com/philippe-ths/ai-coding-workflow/issues/416
[#408]: https://github.com/philippe-ths/ai-coding-workflow/issues/408
