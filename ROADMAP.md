# Chromie roadmap

The primary workflow starts with existing repositories on the homelab.
GitHub inventory and fetch are optional and parked. Provider testing
requires separate authorization. Review [the design](DESIGN.md) first.
Use synthetic data and disposable local repositories for development.

## Planned dual-push setup on a new machine

On a new machine, the goal is to clone from GitHub, sign in to Tangled and run
`chromie setup ~/projects --depth 2` without copying a private mapping
file or looking up repository DIDs by hand. The commands below are proposed.

1. **Tangled CLI contribution.** Propose a private listing command upstream.
   Have `tangled repo list --private --template json` use the OAuth session to return
   repository DIDs, owners, names, knots and visibility. Track
   [private lookup](https://tangled.org/tangled.org/core/issues/5009) and
   [declaration privacy](https://tangled.org/tangled.org/core/issues/5008).
2. **Chromie setup.** Develop against synthetic CLI responses while upstream
   work proceeds. Scan the selected directory or current directory to the
   requested depth. Suggest unique matches within the selected accounts.
   Show existing routes, missing destinations and conflicts. Require
   confirmation of each new pairing and verify ownership, privacy, effective
   URLs, object format and ancestry before configuring Git. Never create
   a destination or push during setup.
3. **Chromie status.** Report tracking information separately from verified
   GitHub and Tangled tips. Distinguish a stale `origin/main` after a push
   through `both` from a partial push, divergence or an unavailable host.
4. **Recovery.** Test fresh clones under different paths on Linux and macOS.
   Detect missing Git includes and rebuild confirmed routes from discovery.
   Preserve existing routes when discovery is incomplete. Keep explicit
   mappings available for renamed or ambiguous repositories.

## Local sources to private Tangled repositories

- **Local discovery implemented.** [Scan tests](tests/local/scan_tests.blood) cover
  working copies, bare repositories, skipped links, unsupported sources,
  path changes and redaction. A native drill also flagged a non-UTF-8 name.
  Enrollment remains explicit. Local jobs have no GitHub dependency.
- **Offline local planning implemented.** [Version 2 jobs](examples/local-jobs.json)
  support a primary directory, explicitly listed extra paths, exclusions and
  exact ID/path mappings. [Tests](tests/local/local_plan_tests.blood) cover conflicts,
  store binding changes, missing sources and exclusion during local capture.
  Planning alone cannot establish destination privacy or detect a replacement
  repository at the same path.
- **Developer dual-push setup implemented.** [Bulk setup tests](tests/dual/setup_tests.blood)
  cover depth, repository boundaries, conflicts, retry and failure isolation.
  [Access tests](tests/dual/access_tests.blood) cover identity, command
  isolation and Git helper listings. A disposable native build configured
  two synthetic checkouts over loopback and recognized them on retry.
  Setup accepts unrelated URL rewrites and rejects redirects of either
  destination. A homelab dry run with an unrelated global rule reported
  the mapped checkout ready. With file-only test remotes,
  a plain Git push updated both main branches.
  The production command has no test origin override. Live privacy still
  requires the developer's independent confirmation.
- **Manual developer push implemented.** `chromie push` pins one commit,
  refreshes `origin/main` on GitHub success and reports Tangled separately.
  [Disposable Git tests](tests/dual/push_tests.blood) cover retries,
  divergence, recovery and concurrent changes. The native preview ran
  from a nested folder. Live validation of the new command still needs
  separate authorization.
- **Tangled preflight.** The service account reported a valid login but CLI
  0.1.0 could not find the private repository by DID through `repo view`.
  The [direct read check](scripts/check-tangled-read.sh) distinguished
  anonymous access, successful authentication, rejected credentials and
  connection failure on loopback with a synthetic helper. In a live homelab
  run the operator reported `authenticated_read`. The anonymous attempt
  failed, then `git ls-remote` succeeded from a temporary bare repository
  as `chromie` using the command-scoped helper and direct knot DID URL.
  The operator independently confirmed the private setting in Tangled's
  web interface. The check neither downloaded Git objects nor pushed refs.
- **Repeated reads verified.** The operator reported that `--repeat` passed
  on the homelab. Both anonymous probes failed and both authenticated reads
  succeeded in fresh bare repositories five minutes apart. This exceeds
  the Git token lifetime requested by CLI 0.1.0. The same OAuth session
  may have remained valid throughout. An accelerated loopback drill stopped
  when the synthetic helper lost access.
- **Object format probe implemented.** The operator script accepts
  `--format`. A loopback Git HTTP drill with synthetic credentials
  distinguished empty and populated SHA-1 and SHA-256 repositories and
  refused rejected credentials. The operator confirmed a live SHA-1 match.
- **Offline manifest check implemented.** [Synthetic tests](tests/tangled/manifest_tests.blood)
  cover the owner pin, changed identity, missing or public visibility,
  duplicate fields, excluded jobs, redaction and lock contention.
  A matching file cannot establish live privacy.
- **Private discovery investigated.** A [Blood probe](tests/tangled/discovery_tests.blood)
  models paginated knot membership and private manifest reads. It excludes
  collaborators' repositories and rejects ambiguous names, malformed pages
  and incomplete reads. The [findings](DESIGN.md#private-tangled-discovery-experiment)
  cover the authentication gap. Live setup still uses explicit mappings.
- **Next.** Obtain a supported Tangled CLI path for authenticated
  `org.tangled.space.listSpaces` and `com.atproto.repo.getRecord` on the
  pinned knot. Validate both against known private repositories with
  separate authorization. Check that discovery can recover a lost mapping
  without changing any installed route.
  Verify the live identity, visibility and object format before any write.
  Test OAuth renewal separately. Keep automated writes to Tangled disabled.
  See [provider validation](#5-provider-validation-under-separate-authorization).

## 0. Git probe — complete

The pinned compiler checks, lints, tests and builds the package. Running the
binary prints Git's version. A unit test checks arguments and the five-second
budget.

## 1. Blood 0.0.25 feasibility — complete for offline development

**Decision.** Continue with pinned Blood and native Git. Proceed to the
offline planner using the [version 1 schema](DESIGN.md#provider-configuration).
Keep provider access disabled. Recheck these probes before toolchain upgrades.

| Area | Linux result | Evidence and limits |
| --- | --- | --- |
| Processes | Pass | [Subprocess tests](tests/process_tests.blood) cover literal arguments, isolated environment, nonzero exits, signals, spawn failures and bounded output on both streams. [Git tests](tests/backup/git_tests.blood) send ref transactions through stdin. |
| Timeouts | Pass | Stalled children expire even with closed pipes. A descendant in the same process group releases its lock. Detached processes remain untested. |
| JSON | Pass | [Typed fixtures](tests/config_tests.blood) preserve 64-bit IDs, reject ambiguous configuration and accept extra API metadata. |
| Filesystem | Pass | [Storage tests](tests/backup/storage_tests.blood) distinguish rename and directory sync failures, contend across processes and recover after killing a staged writer. Power loss and the deployment mount remain untested. |
| HTTP | Pass on loopback | [HTTP tests](tests/github/http_tests.blood) exercise synthetic credentials on stdin, pagination, 401, 403, 429, 5xx, timeouts, disconnects, response limits and cross-origin isolation. The fixture handles one next link. |
| Errors | Pass | An offline source leaves its old refs intact. The next fetch succeeds and the test batch returns 2, then 0 on clean retry. Native probe failures return 1. Neither captured stream exposed planted markers. |
| Testing | Pass | Blood service layers inject failures. Native tests use disposable files, Git repositories and local sockets. A restore after garbage collection matched every ref and sample file and passed `git fsck --full`. |

**HTTPS decision.** Use system curl for discovery while the
[Blood TLS warning](https://github.com/anomalyco/blood#readme)
applies. In a separate manual check, curl 8.24.0 connected to a temporary
OpenSSL server over a private Unix socket. It rejected an untrusted
certificate and a trusted certificate for the wrong hostname (both exit 60).
It returned HTTP 200 for the matching hostname with explicit trust.
This tested [curl certificate checks](https://curl.se/docs/sslcerts.html)
in isolation. On Ubuntu 24.04, curl 8.5.0 also passed these checks and
used the system trust store for the GitHub discovery drill.

## 2. Offline inventory and planning — complete

The [planner tests](tests/github/plan_tests.blood) cover paginated fixtures, exclusions,
private repositories, forks, archives, identity changes and incomplete input.
The CLI emits a deterministic redacted plan without touching backup storage.
Two overlapping native invocations with the same config and 6,000 synthetic
records produced one lock winner. This lock covers that configuration inode
only. Manual GitHub backup also locks the storage root for the entire run.

The [version 2 planner](examples/selective.json) selects local backup by
default, including new repositories. An exact mapping opts a selected
repository into Tangled replication. Exclusions skip both copies. Offline
fixtures cover both config versions and scripted GitHub pages. Manual
capture can now execute the local part of one version 2 decision.

## 3. Local backup and restore — complete for disposable local sources

[Snapshot tests](tests/backup/snapshot_tests.blood) cover empty and repeated captures,
branches and tags, deletions, rewinds, namespace conflicts, moved tags,
corruption, a blocked transaction and a failed checkpoint write.
[Restore tests](tests/backup/restore_tests.blood) recover both sides of divergence and
restore a deleted file after garbage collection with the source offline.
Native drills verified SHA-1 and SHA-256 stores across separate processes.
Real power loss, sustained disk exhaustion and deployment storage remain
untested. Local commands use explicit paths independent of the planner.

## 4. Replication and recovery with local remotes — complete

[Replica tests](tests/backup/replica_tests.blood) cover explicit ref selection, drift,
rejection, unsupported atomic push, changed object format, redirection,
unconfirmed publication and retry after additional local progress.
The native recovery drill verified the secondary after garbage collection
with both source and primary offline. Only the accepted map is replicated.

## 5. Provider validation under separate authorization

The [synthetic tests](tests/github/github_tests.blood) cover authenticated identity,
multi-relation pagination, interrupted discovery, unsafe credential input,
strict response decoding and a loopback curl exchange.

In a live check, `plan-github` verified the owner but initially saw only
public repositories. After the token's repository access changed, discovery
included private repositories too. With empty mappings, both runs returned
only unmapped IDs, exit 2 and empty stderr. A temporary build with smaller
pages followed GitHub's Link headers and reproduced each redacted plan byte
for byte. Matching results with the same token cannot establish completeness.

In a manual TLS drill, the Blood adapter rejected both certificate failures
above and decoded a trusted synthetic response. A disposable build pointed
at static fixtures over the private socket produced the exact redacted
two-page plan, exit 2 for an unmapped ID and empty stderr. Production
commands have no origin or trust override.

[`backup-github`](src/github/github_fetch.blood) now supports one selected repository.
[Offline tests](tests/github/github_fetch_tests.blood) cover native Git authentication on
loopback, redirect refusal, empty repositories, ref and identity changes,
interruption, retry, divergence and recovery. A disposable native build
using a loopback TLS origin and test CA fetched a synthetic repository,
reused its snapshot on retry, preserved its checkpoint during an outage
and restored the original refs, default branch and file offline.
A separate loopback drill used Git's smart HTTP backend with synthetic
Basic authentication. Anonymous and invalid credentials failed. The
checkpoint and refs survived rejection, and a valid retry captured a new
branch in snapshot 2 and restored all refs.

Planning and capture now share one token file. Both loopback drills passed
with the single-token CLI. Planning alone still works with Metadata read
access. Private capture also needs Contents read access.

- With separate approval, compare discovery against an independent list of
  expected IDs, including private repositories. Inspect only the redacted
  plan. Repeat after rotating the GitHub token. Verify revoked access
  fails without a partial plan. Keep Git fetch separate from this check.
- With separate approval, validate live GitHub smart HTTPS reads using a
  dedicated synthetic repository and a read-only token. Restrict the
  drill configuration to that repository.
  Test access loss, retry and offline recovery before scheduling capture.
  Measure full-fetch time and peak space before choosing a space reserve.
- Verify the intended owner, repository DID, knot, explicit private
  visibility and compatible object format independently of Git read access.
- Test OAuth expiry, restart, renewal and revocation without
  prompting or leaking credentials.
- Keep writes disabled until privacy checks work and a specific remote push
  is authorized. Then verify atomic publication and restoration from the
  approved private target. Document any unsupported operation as a blocker.

## 6. Unattended operation and audit

[Status](tests/backup/status_tests.blood) and [integrity](tests/backup/verify_tests.blood) tests cover
stale checkpoints, replica lag, an optional free-space floor, missing refs,
damaged objects and recovery after primary corruption.
In a native drill after garbage collection, deleting one old history ref
left `git fsck --full` clean. `verify-local` detected the loss and exited 3.

The [local runner tests](tests/local/batch_tests.blood) cover dry runs, lock contention,
invalid job lists, partial failures, recovery and retries across stores.
Enrollment is manual and the local runner enables only Git file transport.

On Ubuntu 24.04, the [development setup](scripts/setup-dev.sh) passed a
fresh user install and repeat run. Blood 0.0.25 and Clang 18 passed all 89
tests in default and native release modes. On the host's ext4 filesystem,
SHA-1 and SHA-256 drills recovered exact refs from each copy after garbage
collection. A process file-size limit interrupted capture without advancing
checkpoints. Retry succeeded. Power loss and real disk exhaustion remain
untested.

The [systemd examples](systemd/) passed static verification with a temporary
executable path on systemd 255 and 263. The UTC schedule crossed New Year
correctly. A manual drill used a stale checkpoint and four commits between
runs. One catch-up restored all five reachable commits. Repeating it reused
the same snapshot. A competing directory lock caused exit 4.

The [timer drill](scripts/drill-systemd.sh) exercised both the user and
system managers on systemd 255. Under the dedicated `chromie` account,
the sandbox kept the source directory read-only and both stores writable.
The capability bounding set was empty and `NoNewPrivileges` was active.
A missing source returned 2 without advancing the checkpoint. The scheduled
run replicated snapshot 2 and cleared the alert. Restarting the timer after
a missed event replicated snapshot 3. Both restored repositories passed
full fsck and matched the source refs.

The [alert tests](tests/local/alerts_tests.blood) verify local deduplication, redaction,
recovery and a rejected POST followed by a successful retry on loopback.
The CLI only logs alerts locally.

In a disposable [incident drill](DESIGN.md#respond-to-an-incident), a
fast-forward deleted a file at snapshot 3. A rewind froze snapshot 4
and left the secondary at 3. With the source and primary offline, a copy
of the store restored snapshot 2. The secondary also retained the file
in the parent commit. Both restorations passed full Git integrity checks.
This tested recovery from a copy on the same machine.

- Measure hourly run cost on deployment storage. Set a free-space floor
  and a schedule for the full history scan.
- Verify persistent catch-up across an authorized host reboot. The
  [system drill](README.md#rehearse-a-scheduled-recovery) stops only the timer.
- Design isolated Discord delivery with a protected URL, bounded retries
  and separate acknowledgements.
- Rehearse recovery from independently administered storage without the
  original service account. Obtain explicit authorization separately for
  real notifications and service deployment.
