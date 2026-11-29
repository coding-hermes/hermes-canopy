Release readiness evidence: hermes-canopy-releng-2026-11-01-23-12-01

Target
- Repository: coding-hermes/hermes-canopy
- Canonical remote: git@github.com:coding-hermes/hermes-canopy.git
- Default branch: master
- Candidate SHA: 1853a57359f42c454ccac791cc1072aed7874f01 (supersession chain: e26777ca → 40b687d1f99ea3979247f5d79d43798ef00793b8 on 2026-11-21 → edebec762f9959fb641d98a80a95aba35f2dd950 on 2026-11-26 → 1853a57359f42c454ccac791cc1072aed7874f01 on 2026-11-29; each pass's readings live in its delta section below)
- git ls-remote, GitHub branch API, and origin/master agree on this SHA.
- Existing release tag: v0.2.0, remote peeled commit 65663f2c9551528f6fa2d32bc849da0bc6c1ff15 (unchanged at ls-remote 8a5fbaa8 — tag not moved).
- Release range: v0.2.0..1853a57359f42c454ccac791cc1072aed7874f01, 317 non-merge commits (2026-11-29 fire; was 293 at the 2026-11-26 fire, 157 at the 2026-11-01 fire).

Commit census (2026-11-29 fire at 1853a573; earlier fires' counts live in their delta sections)
- feat: 11
- fix: 30
- perf: 0
- chore: 34
- docs: 24
- test: 3
- ci: 1
- refactor: 0
- other: 214
- breaking footer: none found (grep rc=1, empty)
- breaking subject marker: none found (grep rc=1, empty)
- Sum check: 103 conventional + 214 bookkeeping/repo-custom = 317 total non-merge.
- Proposed semver: v0.3.0 (minor), not authorized for tagging.

CI
- Exact candidate Build run 41366597643: completed success on SHA e26777cacb97e040b271dab8d47717b0189e6be1.
- URL: https://github.com/coding-hermes/hermes-canopy/actions/runs/41366597643
- Exact job build (ubuntu-latest, Go 1.25) completed success. Every listed step completed success, including Build, docs drift, vet, golangci-lint, short tests, context accuracy, integration, MCP SDK canary, PG-backed federation/transport and card tests, frontend build/type-check, gitleaks, Docker build, and deploy.
- Tag-triggered release workflow exists at .github/workflows/release.yml and triggers on v* tags.
- Previous v0.2.0 release workflow run 39539678215 failed at signed manifest generation because RELEASE_SIGNING_KEY was empty; gh secret list currently has no RELEASE_SIGNING_KEY.

Repository release contract
- Project-owned tag workflow: .github/workflows/release.yml.
- Cross-build targets: make build-embed-linux-amd64, make build-embed-linux-arm64, make build-embed-darwin-amd64, make build-embed-darwin-arm64, and make build-embed-windows-amd64.
- Published surface: cross-built binaries, sha256 files, nfpm deb/rpm packages, signed latest.json, GitHub Release upload, and gh-pages stable manifest publication.
- Makefile has no release target and there is no scripts/release* or GoReleaser config.
- make validate-release-manifest-publication passed in the clean candidate worktree.
- CHANGELOG.md has a v0.2.0 section and no Unreleased section or v0.3.0 preparation.
- Dockerfiles exist and CI builds an unpushed local image, but no configured registry/publish contract was found; no Docker publication attempted.

Local and GitReins evidence
- Candidate evidence is bound to clean detached worktree SHA e26777ca. The canonical checkout is dirty with unrelated tracked VFS/GitReins state and an untracked deploy-check temporary file, so it is not a release checkout.
- GIT_CONFIG_GLOBAL=/dev/null go test -short -count=1 ./... passed in the clean candidate worktree; all packages completed successfully.
- make validate-release-manifest-publication passed.
- Candidate-bound gitreins guard completed with rc=0 but DEGRADED PASS: secrets clean; go_build, go_lint, and go_tests skipped because no Go files were in working-tree scope. This is bounded evidence, not a comprehensive full verdict.
- The repository's current .gitreins/verdicts/verdict.json is PASS/COMPLETE for earlier commit 9aaf7c27 and is not candidate evidence. No candidate-bound full GitReins verdict is available.
- Board validator: RESULT: OK with 517 inherited warnings; no new validation failure was observed.

Dogfood and deployed surface
- Committed .coding-hermes/dogfood-log.md remains PROMISING-BUT-ROUGH, with open user-facing findings and partial or unverified install cells. It is not a clean release gate.
- Deployed canopyd reports v0.2.0-143-g4ed731a9, built 2026-10-29T21:00:00Z, not the current candidate. check-deploy-staleness.sh reports CURRENT against its watched source set, but no release-candidate deployment is proven and the binary carries a development-distance version.

Blockers and decision
- NO-GO / NO-CUT.
- This scheduled readiness tick is not explicit cut authorization; no RELEASE-cut authorization names v0.3.0.
- INT-CI-005 remains pending: RELEASE_SIGNING_KEY is absent, so signed manifest and gh-pages publication are blocked.
- v0.2.0 has a remote tag but gh release list shows only v0.1.0; do not move or recreate the existing v0.2.0 tag.
- FTR-06 remains in_progress for signed native cross-platform artifacts and owner-controlled credentials.
- CHANGELOG/version preparation is incomplete, and no candidate-bound full GitReins verdict or published artifact verification is available.
- No tag or GitHub Release was created. No existing tag was moved.

---

## Sweep 2026-11-21 — tick hermes-canopy-releng-2026-11-21-12-28-55 (first fire)

Delta only. Everything below re-measured 2026-11-21T12:40Z–12:58Z; sections above are the
2026-11-01 record and stand as history.

Candidate and inventory
- Candidate d3113afeae5583d9b3465063259bdbaf31e7f068, which is simultaneously local HEAD,
  origin/master and the gitlab mirror master; `git rev-list --left-right --count
  origin/master...HEAD` = 0 0 on both. The 11-01 candidate e26777ca is superseded.
- 87 files under product paths changed between the last certified candidate (23b910bf; the 11-01
  record names e26777ca — both give 87, they differ only in bookkeeping paths) and HEAD, excluding
  releng/, .coding-hermes/ and reports/, so the 11-01 content evidence cannot be carried forward.
  118 commits separate e26777ca from HEAD.
- Inventory since the last release artifact v0.2.0 (tag object 8a5fbaa8, peels 65663f2c,
  authored 2026-10-20T22:38:18-05:00): 250 non-merge commits, 254 files changed.
  - release-bearing classes: feat 11, fix 29, docs 23, chore 23, test 3, ci 1
  - bookkeeping classes: board 126, releng 6, foreman 6, qa 3, dogfood 2, ops/env/wip 3
  - breaking: 0 subject `!` tokens and 0 `BREAKING CHANGE` footers across the whole range
  - semver derived: **minor** → proposed v0.3.0 (proposal only, still unauthorized)

CI truth on HEAD
- Actions run 44891600918 on d3113afe: completed / success, one job `build (ubuntu-latest, 1.25)`,
  all 27 steps success — Set up job, checkout, setup-go, tidy, build, README docs drift check,
  vet, golangci-lint, short tests, GAP-098 context-selection accuracy, integration tests,
  MCP SDK canary pin, MCP SDK canary, PG-backed federation+transport, PG-backed card API,
  setup-node, frontend install/build/type-check, gitleaks install, gitleaks detect,
  docker build, deploy.
- Release-workflow runs on tags: exactly one, 39539678215 on 65663f2c (2026-10-21T03:38:24Z),
  completed/failure. No tag has been pushed since.

Version hygiene
- Makefile:19 `VERSION ?= $(shell git describe --tags --always --dirty)` — version is derived,
  there is no version file to bump.
- The candidate therefore self-reports `v0.2.0-274-gd3113afe-dirty`. The `dirty` suffix comes
  from the shared checkout's tracked `.gitreins/tasks.yaml` edit, not from a product change
  (`git status --porcelain` shows only that one path).
- CHANGELOG.md's newest section is still `## [v0.2.0] - 2026-10-21`; there is no `Unreleased`
  section and no v0.3.0 preparation. Gate arm 2 does not hold.
- Cumulative across the range the CHANGELOG convention has lapsed: the v0.2.0 section is the
  last promotion, so 250 commits are undocumented in-tree.

Deployed-binary staleness
- /home/kara/bin/canopyd built 2026-11-21T12:43:24Z with commit=d3113afe (version
  v0.2.0-274-gd3113afe-dirty); pid 418864 restarted 12:43:27Z listening on *:8091.
- Live /healthz: status ok, commit d3113afe, build_time 2026-11-21T12:43:24Z, db up,
  schema_version 49, embedded_migrations 49, relay air_gapped/disabled.
- scripts/check-deploy-staleness.sh: CURRENT (watched source 6aa480ad).
- Net: the 11-01 staleness finding is cleared — the deployed surface is candidate-equivalent.
  Gate arm 6 still fails on the `dirty` version suffix, which needs one rebuild from a clean
  checkout, not a code change.

Release tooling
- The repo's release path is workflow-only and sound at the build stage: release.yml runs the
  five `make build-embed-*` targets (all five verified present and resolvable via `make -n`),
  generates checksums, builds deb/rpm with nfpm v2.43.0, generates the signed manifest,
  validates the publication contract, pushes latest.json to gh-pages, uploads Release assets.
- There is no `make release` target, no scripts/release*, no goreleaser config and no
  docs/releases — the tag→workflow→signed-manifest→gh-pages path is undocumented in-tree.

Blockers (unchanged in kind; one arm newly satisfied)
- RELEASE_SIGNING_KEY is still absent: `gh secret list -R coding-hermes/hermes-canopy` returns
  no secrets at all. release.yml refuses to publish unsigned and hard-fails at
  "Generate signed release manifest" — proven by run 39539678215. INT-CI-005 remains pending.
  This is an owner-supplied credential; not worker-executable.
- v0.2.0's publish leg never completed: the remote tag exists, `gh release list` shows only
  v0.1.0, so neither the Release object nor the binary/manifest assets exist for v0.2.0.
  The tag must not be moved or recreated; the gap needs explicit disposition.
- No cut authorization names v0.3.0, and a scheduled readiness sweep is not authorization.
- No candidate-bound GitReins verdict: no verdict under .gitreins/history mentions
  d3113afeae5583d9b3465063259bdbaf31e7f068. CI is the authority for this candidate.

Decision
- NO-GO / NO-CUT. No tag created, no release published, no existing tag touched.
- Gate arms as of this sweep: arm 1 clean-scoped-tree partial (one tracked vcs-state file),
  arm 2 FAIL (no v0.3.0/Unreleased), arm 3 FAIL (no signing key), arm 4 PASS (run 44891600918
  exact head), arm 5 FAIL (v0.2.0 Release object still absent), arm 6 FAIL (dirty suffix).
- Filed RELEASE-CANOPY-2026-11-21 for the one worker-executable gap (CHANGELOG v0.3.0
  promotion + release-path documentation). Signing key and cut authorization stay with the owner.
- Wave budget 2 carried unused: CI is green at the candidate and every remaining blocker is
  either owner-gated or a single bounded repo task belonging to the foreman, so there was no
  attributable red to hand a releng worker.

Candidate reconciliation (shared checkout moved mid-sweep)
- The measurements above were taken against d3113afe. While this sweep ran, a sibling foreman
  committed into the same shared checkout twice: ad63f9f1 (adds scripts/canops02-sse-probe.sh and
  scripts/canops03-member-probe.sh plus their CAN-OPS-02/03 evidence) and ca31084f (board +
  .gitreins/tasks.yaml bookkeeping, closes CAN-OPS-02/03).
- Product runtime scope is unchanged across d3113afe..87a8ecef: the only non-bookkeeping paths are
  the two probe scripts, so the census, semver derivation and gate arms above still stand.
- CI: d3113afe run 44891600918 completed/success. ca31084f run 44906324624 and this tick's
  board-only commit run 44906489729 were in_progress at 2026-11-21T12:58Z — not yet proven.
  Anyone re-opening the cut decision must re-confirm CI on the then-current tip.

---

## Sweep 2026-11-21 — tick hermes-canopy-releng-2026-11-21-12-28-55 (third fire; fire-c)

Firing ordinal corrected after publication: this tick id has now fired three times, not two.
Fire a is this document's first section, committed as 87a8ecef. Fire b, a mid-tick candidate
reconcile, committed as 5a1cea47 and appended 12 lines to the fire-a section without opening a
section of its own — which is why fire a and fire b are not two headings. Fire c is this section.
The earlier "second fire / re-fire" heading was an undercount and is superseded here.

Delta only; the fire-a section stands and its decision is carried, with the candidate/CI binding
superseded to the newer tip.

Identity at re-measure (2026-11-21T13:24Z–13:31Z)
- Candidate 40b687d1f99ea3979247f5d79d43798ef00793b8, simultaneously local HEAD, origin/master and
  the gitlab mirror master; `git rev-list --left-right --count <remote>/master...HEAD` = 0 0 on both.
- d3113afe is a strict ancestor of the new tip (`git merge-base --is-ancestor` rc=0). Six commits
  separate them: ad63f9f1, ca31084f, 87a8ecef, dc739739, 5a1cea47, 40b687d1.

Product surface: unchanged
- `git diff --name-only d3113afe..40b687d1` excluding `.coding-hermes/`, `.gitreins/`, `reports/` and
  `releng/` returns exactly two paths: scripts/canops02-sse-probe.sh and scripts/canops03-member-probe.sh.
  Both are operator probe scripts added by ad63f9f1; neither is compiled into canopyd.
- The rest of the delta (9 files, 375 insertions, 14 deletions) is board, evidence and .gitreins
  bookkeeping. The first fire's census, semver derivation, tooling inventory and gate arms 2/3/5
  therefore carry forward unchanged; only the CI binding and arm 6 move.

CI truth on the new tip
- Run 44906754678 on 40b687d1: Build, push, completed/success, run_attempt 1. One job
  `build (ubuntu-latest, 1.25)`, completed/success on the SHA's check-runs.
- The intervening bookkeeping commits each minted their own green run — 44906324624 (ca31084f),
  44906489729 (87a8ecef), 44906698441 (5a1cea47), all attempt 1 success — so the workflow is not
  path-filtered away from board/evidence commits.
- The prior fire's run 44891600918 on d3113afe stays green but is no longer the tip binding.

Version hygiene: arm 6's premise resolved
- `git describe --tags --always --dirty` at the new tip = `v0.2.0-280-g40b687d1`, with NO `-dirty`
  suffix: the tracked .gitreins/tasks.yaml edit that dirtied the first fire's candidate is now
  committed. The working tree carries only the untracked .gitreins/review-state.json (agent vcs
  state, not product).
- CHANGELOG still tops out at `## [v0.2.0] - 2026-10-21` with zero Unreleased markers — arm 2 stays FAIL.
- Inventory restated at the new tip: 280 commits / 255 non-merge / 254 files since v0.2.0; conventional
  classes feat 11, fix 29, docs 23, chore 25, test 3; 0 subject `!` markers and 0 `BREAKING CHANGE`
  footers; path-classified 74 material commits vs 181 bookkeeping. Minor → v0.3.0 remains a proposal.

Deployed surface
- /home/kara/bin/canopyd unchanged: built 2026-11-21T12:43:24Z, commit=d3113afe, version
  v0.2.0-274-gd3113afe-dirty, pid 418864 on *:8091; /healthz status ok, db up, schema_version 49.
- scripts/check-deploy-staleness.sh: CURRENT (watched source 6aa480ad, lag -69344s under the 43200s
  threshold); crash-loop delta 0, db container healthy.
- The deployed commit is d3113afe, not the tip, but the only product-path delta is those two shell
  probes, so the deployed binary is candidate-equivalent for this re-fire. Not a new finding.

Blockers: unchanged in kind
- RELEASE_SIGNING_KEY still absent — `gh secret list -R coding-hermes/hermes-canopy` returns nothing.
  release.yml still cannot publish; tag run 39539678215 remains the proof. INT-CI-005 pending and
  owner-supplied.
- v0.2.0 still has no GitHub Release object: `gh release view v0.2.0` → release not found;
  `gh release list` shows only v0.1.0 (2026-09-21). Tag refs are identical on both remotes and must
  not be moved or recreated.
- No candidate-bound GitReins verdict: no `.gitreins/history` file mentions 40b687d1 (d3113afe has 10
  and ad63f9f1 has 12, all predating the tip). CI remains the authority.
- No cut authorization names v0.3.0; a scheduled readiness sweep is not authorization.

Decision
- NO-GO / NO-CUT, unchanged in kind, carried with a superseded binding. No tag created, no tag moved,
  no Release published, no worker dispatched.
- Gate arms at the new tip: arm 1 partial (untracked review-state.json only), arm 2 FAIL, arm 3 FAIL,
  arm 4 PASS (run 44906754678 on the exact head), arm 5 FAIL, arm 6 PASS (clean version string).
  Arm 6 flips from FAIL to PASS only because the dirty vcs-state file got committed — not because of
  any release work.
- RELEASE-CANOPY-2026-11-21 still owns the only worker-executable gap (CHANGELOG v0.3.0 promotion +
  release-path doc). Wave budget 2 carried unused again: every remaining arm is owner-gated or belongs
  to that row.

## Delta 2026-11-26 (tick hermes-canopy-releng-2026-11-26-06-11-29)

Third fire of this artifact's lineage; earlier fires left no ledger keys — this fire's decision is
mirrored to the ledger under `/project/hermes-canopy/release/2026-11-26-0611` (namespace hermes-canopy).

Surfaces that moved since the 2026-11-21 re-fire (prior reading → current):

- Candidate: 40b687d1 → edebec762f9959fb641d98a80a95aba35f2dd950 (= origin/master = local HEAD;
  rev-list left-right 0 0 on origin; gitlab/master is 1 bookkeeping commit behind — the 2026-11-26
  pm-tick board commit had not been mirrored at measure time). Product-path delta 40b687d1..HEAD is
  13 paths across 4 commits (e1d3be5c release-prep docs, 85d0bc34 SPEC-023 port, 2f42e4a1 README
  targets doc, 7bc72a06 Wails desktop-shell spec + generated wailsjs bindings): all CHANGELOG /
  README / docs / specs / generated-frontend-bindings. Go-path delta d3113afe..HEAD (`*.go`, cmd/,
  internal/, pkg/, go.mod, go.sum): 0 paths. No shipped-behaviour change since the prior candidate;
  the census extension is bookkeeping-class.
- Census: strict census v0.2.0..HEAD = 293 non-merge commits, sum_check 293 OK (was 255 non-merge).
  feat 11, fix 29, docs 24, chore 33, test 3, ci 1, non-conventional 14, other-conventional 178
  (board 152, foreman 6, releng 6, ops 3, qa 3, spec 2, dogfood 2, evidence 1). feat/fix unchanged
  from the prior fire; breaking_subjects 0, breaking_footers 0. Semver proposal unchanged: v0.3.0
  (minor), not authorized. The CHANGELOG v0.3.0 section (dated 2026-11-22) documents the prep range
  to d3113afe; the 44 non-merge commits added since are board/spec/docs bookkeeping with no new
  feat/fix, so the section needs no material update.
- CI: exact-SHA edebec76 Build check-run 139726317889 "build (ubuntu-latest, 1.25)" completed
  success, attempt 1, 1 annotation. Tag-triggered release workflow unchanged; its last executed run
  is still 39539678215 (failed at signed manifest, 2026-10-21).
- Gate arms: arm 2 FAIL → PASS (e1d3be5c promoted the v0.3.0 CHANGELOG section and added a fresh
  empty Unreleased section, plus docs/releases/README.md release-path doc); arm 4 re-measured PASS
  (make validate-release-manifest-publication rc=0); arm 6 re-measured PASS (git describe
  --tags --always --dirty = v0.2.0-320-gedebec76, no dirty marker; tree carries only untracked
  .gitreins/review-state.json and .coding-hermes/evidence/qa-20261121T124324Z/). Arms 1/3/5: arm 1
  deployed canopyd now runs under NEW pid 433553 (supersedes prior note's pid 418864) serving the
  SAME build (commit d3113afe, build_time 2026-11-21T12:43:24Z, /healthz ok, schema_version 49);
  its version string v0.2.0-274-gd3113afe-dirty carries a build-checkout dirty marker, not a
  candidate defect — Go-path delta deployed→HEAD is 0 paths, so the deployment remains
  candidate-equivalent in shipped behaviour. Arm 3 still FAIL (gh secret list empty —
  RELEASE_SIGNING_KEY still absent, INT-CI-005 premise re-verified live 2026-11-26). Arm 5 still
  FAIL (gh release list shows only v0.1.0; v0.2.0 still has no Release object).
- GitReins: re-probed — no verdict.json in .gitreins/history names edebec76 or 40b687d1. No
  candidate-bound verdict; CI remains the authority. Dogfood: no new dogfood evidence committed
  since the prior fire; PROMISING-BUT-ROUGH reading carried with its provenance.

Decision: NO-GO / NO-CUT carried to candidate edebec762f9959fb641d98a80a95aba35f2dd950. No tag
created, no tag moved, no Release published, no worker dispatched. Remaining blockers, in the
release path's own gate order (per docs/releases/README.md): (1) RELEASE_SIGNING_KEY absent —
release.yml aborts at the signed-manifest step BEFORE any publication, so a v0.3.0 tag pushed today
dies as an orphan tag with zero Release assets (owner credential, INT-CI-005); (2) no owner
authorization names a v0.3.0 cut — this scheduled sweep is not authorization; (3) v0.2.0 Release
backfill decision (owner). The worker-executable gap closed on 2026-11-22 (RELEASE-CANOPY-2026-11-21
complete: CHANGELOG promotion + release-path doc). WAVE_BUDGET 1 carried unused: every remaining
blocker is an owner decision or owner credential, and dispatching a worker at any of them would be
duplicate work the owner already holds. Unblock path: set RELEASE_SIGNING_KEY (or gate the signing
step explicitly), obtain owner authorization naming the version and baseline SHA, then cut via the
tag push described in docs/releases/README.md — the tag push IS the publication action; do not run
gh release create beside it.

---

## Sweep 2026-11-29 (tick hermes-canopy-releng-2026-11-29-15-28-21)

Candidate superseded to 1853a57359f42c454ccac791cc1072aed7874f01 = local HEAD = origin/master
(fetched with --no-tags; a fetch of refs/heads/main is refused remotely — the default branch is
master). Re-measure, not carry: the tip advanced past edebec76 with a real product-path delta.

Product delta edebec76..1853a573: exactly 2 Go paths — internal/transport/webrtc_production.go and
internal/transport/webrtc_production_test.go — the REVIEW-CANOPY-005 pion determinism fix (product
commit 313c21a3031f1280d2556895390a19d8483b30cf, merged 2026-11-26 after the edebec76 candidate was
bound). All other changed paths (35 total) are board/evidence/bookkeeping (.coding-hermes,
.gitignore, .gitreins/tasks.yaml).

Census: see the refreshed header block — 317 non-merge, feat 11 / fix 30 / docs 24 / chore 34 /
test 3 / ci 1 / perf 0 / other 214, zero breaking markers (both structural checks rc=1 empty).
Proposed bump v0.3.0 minor, NOT authorized.

CI at the exact candidate SHA: run 46238351020, check-run 141269321779, job build
(ubuntu-latest, 1.25) completed success. One annotation, warning-level: Node.js 20 actions
deprecation (checkout@v4, setup-go@v5, setup-node@v4, golangci-lint-action@v7 forced to Node 24) —
toolchain notice, no gate change. Every Build run 11-26..11-29 succeeded (45850566420 through
46238351020), so board/evidence carriers are not path-filtered out.

GitReins: .gitreins/history/2026-11-26/{26dcafb7,626d8a64,8b3c36a1}/verdict.json all carry
commit=313c21a3031f1280d2556895390a19d8483b30cf. 26dcafb7 passed=true tier2_skipped=false (verdict
id aea6ce9e, tier1+tier2 COMPLETE/PASS per the REVIEW-CANOPY-005 closeout); 626d8a64 passed=true;
8b3c36a1 passed=false = the documented z.ai-429 provider death ("NOT merits" per the row's
foreman_note), superseded by same-commit PASS. grep -rl 1853a573 .gitreins/history → no matches
(rc=1): no verdict names the tip. Binding: 313c21a3 is an ancestor of 1853a573 and
git diff --name-only 313c21a3..1853a573 returns only bookkeeping paths (zero Go) — the tier1+tier2
PASS carries to the tip as BOUND-VIA-ANCESTOR. CI remains the release authority.

Deployed: systemd user unit canopy-canopyd active, MainPID 1822594, /proc/1822594/exe →
/home/kara/bin/canopyd, started 2026-11-28 06:00:40 -05, NRestarts 0. Live /healthz: version
v0.2.0-333-g6598d8e7, commit 6598d8e7, build_time 2026-11-28T11:00:01Z, status ok,
schema_version 49 = embedded_migrations 49, db up. Version string is clean (no -dirty). Go-path
delta 6598d8e7..1853a573 is empty → deployment candidate-equivalent on shipped behaviour
(redeployed 11-28; supersedes the 11-26 pid 433553 reading).

Gate arms at 1853a573: arm 1 PASS (git status --porcelain empty at sweep time); arm 2 PASS
re-verified (grep -cE '^## \[v?0\.3\.0\]' CHANGELOG.md = 1); arm 4 PASS (exact-head run
46238351020 success); arm 6 PASS-equivalent (deployed binary candidate-aligned on Go paths, clean
version string); arm 3 FAIL (gh secret list rc=0 prints nothing — RELEASE_SIGNING_KEY still
absent, INT-CI-005 premise re-verified live 2026-11-29); arm 5 FAIL (gh release list shows only
v0.1.0 — v0.2.0 still has no Release object).

Known-issue inventory for future v0.3.0 notes (all own open rows): QA-HERMES-CANOPY-43-R2 (filed
2026-11-29 from battery hermes-canopy-qa-2026-11-29-04-27-34 at 2409a1b8: full suite segfaults
under ulimit -v 3145728KB on a clean JIT agent — internal/card/duckdb, internal/handler,
internal/transport; uncapped suite green; hosted CI unaffected), QA-HERMES-CANOPY-063 (P2:
production compose image builds canopyd without -tags embedui → API-only stack, root GET 404),
QA-HERMES-CANOPY-062 (P3 harness: node bootstrap dies on a /tmp write error misreported as
offline), CAN-OPS-006 (P3 deferred attribution, review 2026-12-12). Dogfood: PROMISING-BUT-ROUGH
carried (run 17, 2026-10-20) + DF-HERMES-CANOPY-101 ci-pass canary FAIL (2026-11-20); no new
dogfood evidence since the 11-26 fire.

Decision: NO-GO / NO-CUT carried, candidate rebound to 1853a573. No tag created, no tag moved, no
Release published, no worker dispatched (WAVE_BUDGET 2 unused — no worker-executable gap exists:
the signing credential, the cut authorization and the v0.2.0 Release reconcile are owner
decisions, and every finding already owns an open row, so no RELEASE-* row was filed). Unblock
path unchanged: set RELEASE_SIGNING_KEY (INT-CI-005), obtain owner authorization naming the
version and baseline SHA, then cut via the tag push per docs/releases/README.md — the tag push IS
the publication action; do not run gh release create beside it.


