# Chromie design

The homelab's existing Git repositories are the source of truth. Discovery,
snapshot capture, replication between local stores and recovery work offline.
Provider writes require an explicit developer push. Scheduled jobs stay local.

## What survives a bad sync?

A replica answers “what can I clone now?” A backup must also answer “what did
main and the release tags point to before Tuesday's incident?” Even a valid
fast-forward can delete every file. Keep the exact ref map of each distinct,
verified observation locally. Advance a separate set of convenient restore
refs conservatively. Replicate only those refs to Tangled.

```text
Existing working copies and bare repositories on the homelab
    ↓ local branches and tags
Chromie → private bare store per local job ID
              ├── historical snapshots and manifests
              └── accepted branches and tags → mapped private Tangled repo (planned)
```

Scope is complete Git objects reachable from observed branches and tags,
including annotated tag objects. Record the default branch separately.
Git LFS payloads, submodule repositories, issues, releases and other hosting
metadata need separate coverage. Report known gaps. An hourly poll can miss
changes between runs. Measure exposure from the last verified success per
copy, even if the timer fired on schedule.

Local history shares a disk and a writer. Tangled can lag and lacks the
historical ref maps. Neither protects against every compromise. Before relying
on this as the sole backup, arrange independently administered, versioned or
offline storage of consistent bare repositories and manifests. Test restoring
it without the service account. Never give Chromie permission to expire it.

## Local discovery and selection

The [scanner](src/local/scan.blood) looks one level below a trusted source directory.
It skips symlinks, rejects gitfiles and checks repository layout, object
format and symbolic HEAD. It counts filenames Blood cannot represent as
UTF-8. This inventory does not read a remote or run a full integrity scan.
With a job list, compare canonical source paths exactly. A rename leaves
the previous job unmatched and the new path unlisted.

The [local planner](src/local/local_plan.blood) uses [version 2 jobs](examples/local-jobs.json)
under the same directory lock as the [local runner](#local-batch-execution).
The primary directory must be separate from stores and replicas. Each job
is an immediate child or a separate explicit path. An exclusion must match
an immediate child path or a listed job. Exclusions take precedence before
probing a source. The raw `scan-local` comparison remains a one-directory
inventory independent of policy.

Local IDs are operator-assigned. Each mapping pins the local ID, exact source
path and repository DID URL. Validate the entire configuration before any
job runs. Reject duplicate mappings, reused destinations and mismatched
ID/path pairs, even for excluded jobs. A plan checks existing store bindings
and flags missing stores for enrollment. It cannot detect a different
repository installed at the same path. Use `verify-local` for integrity.

Keep working copies current independently. Chromie never pulls changes
from their upstreams or promotes remote-tracking refs. Never infer a
destination from a folder name or Git remote. The `local_and_tangled`
decision records intent only. Require independent verification of destination
identity and privacy before any push. Local replicas remain separate.

## Developer dual pushes

The [folder command](src/dual/command.blood) walks trusted directories with
an explicit depth limit. Its selection is independent of scheduled backups.
Only an operator-confirmed private destination with an exact path and GitHub
identity match is eligible. The [installer](src/dual/setup.blood) blocks
inherited remote and branch overrides. It previews the proposed URLs in
one Git process using temporary config entries. Git applies its own URL
rewrites in the checkout. The exact fetch and push lists must match the
original GitHub URL and pinned Tangled destination before and after
installation. Listings stay in memory. Global settings are unchanged.

During apply, a [read-only probe](src/dual/access.blood) asks Git's HTTPS
helper for the object format and refs in a disposable bare repository.
Anonymous success, missing credential exchange, incompatible formats or
unknown ancestry block installation. The probe cannot establish ownership,
privacy or push permission. A developer push remains a manual operation.
Never use the operator flag to authorize unattended publication.

The private directory lock serializes a batch. Create the per-ID include
exclusively and activate it with one local Git config update. An interrupted
attempt can reuse an identical file. Never overwrite a different one.
Git's `branch.main.pushRemote` selects `both` while `branch.main.remote`
stays on `origin`. The two pushes are independent. Removing a mapping
from JSON does not revoke an installed route. Remove its local include.

The [developer push command](src/dual/push.blood) locks the private
configuration directory and requires an independently confirmed mapping.
The [sender](src/dual/push_git.blood) uses a disposable bare repository
with read access to the checkout's object database. This isolates Git from
checkout hooks, extra refspecs and URL rewriting. Only the captured commit
and `refs/heads/main` are passed to each push. The command accepts Git's
porcelain acknowledgement for that ref. An interrupted or ambiguous
response leaves that host unconfirmed.

Only GitHub success permits a compare-and-swap update of `origin/main`.
A concurrent tracking change is preserved and reported. Tangled requires
the existing access probe and a route recheck. The probe cannot establish
privacy. The two operations are independent and a retry captures the
current local tip. Neither path authorizes unattended replication.

### Private Tangled discovery experiment

The [offline probe](tests/tangled/discovery_probe.blood) models the reads
needed to rebuild suggestions on another machine. The Tangled web client
stores [private name declarations](https://tangled.org/tangled.org/core/blob/ecd3fb6347204ac0877ee3e128e63a0600aad2d6/web/src/lib/api/declaration.ts)
in Pocket. A scan of public owner records can miss them.

1. Start with a trusted GitHub owner, authenticated Tangled account DID
   and pinned knot. Page through [`org.tangled.space.listSpaces`](https://tangled.org/docs/api/knot/#orgtangledspacelistspaces)
   on that knot. The [knot implementation](https://tangled.org/tangled.org/core/blob/ecd3fb6347204ac0877ee3e128e63a0600aad2d6/knot2/crates/knot-xrpc/src/space.rs)
   returns sorted DIDs and uses the last DID as the cursor. A missing
   result never justifies removing or replacing an existing mapping.
2. Membership includes collaborators. For each DID, read
   `org.tangled.repo.manifest/self` via `com.atproto.repo.getRecord`.
   Require the matching repository DID, explicit private visibility and
   the authenticated owner. Discard partial results on any failed read.
3. Compare unique lowercase names within the selected accounts. Treat a
   match as a suggestion only. Require explicit confirmation of the DID,
   then recheck privacy, Git routes, object format and ancestry before setup.

The [CLI's published OAuth scopes](https://tangled.org/oauth-cli-client-metadata.json)
include both reads. The [web client](https://tangled.org/tangled.org/core/blob/ecd3fb6347204ac0877ee3e128e63a0600aad2d6/web/src/lib/api/leases.ts)
requests service authorization for the specific knot and method. CLI
0.1.0's [`util api`](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/cli/src/commands/api.rs)
sends a plain HTTP request even with a selected account. A loopback check
with a synthetic account confirmed both requests lacked authorization.
Keep the experiment offline until the CLI can perform the authenticated
reads itself. Never extract session state or reuse Git credentials for XRPC.

## Optional GitHub inventory and policy

The following workflow applies only to the separate GitHub commands. It
is outside the local scan and scheduled local job path.

1. Take one nonblocking exclusive lock on a stable file in the private state
   directory for the entire run, including manual runs. Confirm the expected
   persistent mount and free space. Fail closed on missing storage.
2. Validate the versioned JSON configuration outside the checkout. Keep real
   mappings out of source control. Each one pins the expected full name and
   a manually verified private HTTPS knot URL with the **repository** DID.
3. Verify the authenticated GitHub identity. Page through
   [GET /user/repos](https://docs.github.com/en/rest/repos/repos#list-repositories-for-the-authenticated-user)
   with `affiliation=owner` and `visibility=all`. Accept pagination only on the
   expected HTTPS API origin. Check owner and ID, deduplicate and reject
   conflicting entries. Incomplete discovery stops the run without mutations.
   A complete response still only covers repositories visible to the token.
4. Apply the [configured selection rules](#provider-configuration). Version 2
   defaults to local coverage of newly visible owned repositories. Only
   explicit mappings can select Tangled. Flag missing mapped sources, renames,
   transfers and name reuse. Never rebind IDs, infer deletion or remove stored data.
5. Reject duplicate destinations, unexpected hosts, credentials in URLs,
   redirects and unsafe paths. Bind each ID to its original destination in
   state. Require review for changes. Verify destination identity, privacy
   and compatible Git object format before writing. If private visibility
   cannot be established reliably, keep remote writes disabled. A successful
   login or a DID alone proves no visibility setting.

Process selected repositories serially. A dry run may read inventories and
remote refs and fetch into isolated temporary storage for ancestry checks.
It must leave backups, checkpoints and remotes unchanged, skip Discord and
report unknown checks honestly. A credential helper may renew its own session.
Use fixtures for offline work.

### Provider configuration

The [decoder](src/config.blood) accepts the same fields for [version 1](examples/config.json)
and [version 2](examples/selective.json). Both planners use the same rules.
Unknown or duplicate fields at either level are invalid. Only `include` may
be omitted. Omission selects all visible owned repositories, an empty array
selects none and explicit null is invalid.

| Field | Value |
| --- | --- |
| `version` | Integer `1` for mapping review or `2` for local backup by default |
| `owner` | One personal GitHub login |
| `storage_root` | Normalized absolute Linux path other than `/`, without control characters |
| `include` | Optional array of exact `owner/name` strings |
| `exclude` | Array of `owner/name` strings, possibly empty. Version 1 matches exactly. Version 2 ignores ASCII case. |
| `mappings` | Array of objects with `id`, `full_name` and `destination` |

Use a positive JSON integer for the GitHub repository ID and decode it
directly to `u64`. Keep IDs, full names and destinations unique. Require the
configured owner in every name. Reject case-only duplicates within a rule
list or the mapping list. Exclusion takes precedence over inclusion and
mapping. Rules match names, so revisit them after a rename. Only mappings
pin a stable repository ID.

For this draft, destinations must use `https://knot1.tangled.sh/` followed by
a [PLC identifier](https://web.plc.directory/spec/did-plc). A valid string
does not establish identity or privacy. Likewise, path validation cannot
confirm a mount or detect symlinks. Check these separately before writes.
Keep authentication and webhook secrets entirely outside this schema.

### Offline inventory and decisions

`plan CONFIG INVENTORY` reads UTF-8 regular files up to 1 MiB and 16 MiB
respectively. It rejects final-component symlinks. Both offline commands
hold an exclusive nonblocking lock on the open config file. This covers
concurrent readers of the same inode. A replaced or copied config is a
different lock. Future writers must use the stable run lock described below.
Offline planning never opens the storage root or starts a child process.

The [inventory envelope](examples/inventory.json) declares the configured
owner, `complete: true`, a positive `page_count` and one entry for every
page from 1 through that count. Use one empty page for an empty account.
The planner checks the declaration and page sequence. Only the producer can
attest that the export covered every accessible repository.

Each repository requires `id`, `full_name` and `private`. Extra GitHub fields
are allowed. Check `owner.login` when supplied. Private, archived and forked
repositories follow the same rules. Deduplicate repeated records with equal
decoded fields. Reject conflicting IDs or case-insensitive name collisions
before emitting a plan.

After exclusions, a new ID using a mapped name gets `name_reused`, a mapped
ID with a changed name gets `renamed` and an absent mapped ID gets `missing`.
These require review even outside the allowlist. None falls back to local
selection or inherits a destination. An owner mismatch invalidates the input.

| Remaining case | Version 1 | Version 2 |
| --- | --- | --- |
| Selected, exact ID and name mapping | `would_backup` | `local_and_tangled` |
| Selected, no mapping | `unmapped` (review) | `local_only` |
| Outside allowlist, exact mapping | `not_included` | `not_included` |
| Outside allowlist, no mapping | `unmapped` (review) | `not_included` |

Planning makes no changes. Manual GitHub capture requires a selected version 2
ID. The local batch runner still requires manual enrollment.

## Credentials and transport

- **GitHub**. One fine-grained token grants read-only Metadata and Contents
  access for discovery and capture. Its repository scope applies to both.
  Covering all personal repositories grants read access even to excluded
  projects. Selecting repositories individually can leave a discovery gap.
  Track expiry and rotate outside Chromie.
- **Tangled**. The [CLI guide](https://tangled.org/docs/guides/cli/) and
  installed 0.1.0 help describe per-checkout HTTPS setup and a fresh token
  from the account's personal data server on each push. Bootstrap OAuth once
  interactively as the dedicated service user with
  `tangled auth login <handle> --no-browser`. Protect the callback and retain
  a private, writable session directory across restarts. In CLI 0.1.0,
  [repository lookup](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/cli/src/context.rs)
  goes through the appview even for a DID. Both `repo view` and
  [helper setup](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/cli/src/commands/git.rs)
  depend on that lookup. A missing index entry leaves visibility unknown.
  The [manual check](scripts/check-tangled-read.sh) uses a direct
  [knot URL](https://tangled.org/docs/reference/identifiers/) with a
  command-scoped Git helper and a pinned account. The helper requests a
  push token. The [knot reader](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/knot2/crates/knot-xrpc/src/lib.rs)
  accepts both fetch and push tokens in that release. Never infer targets or
  install a global helper.
- **Visibility**. Require a current, authenticated
  [repository manifest](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/lexicons/org/tangled/repo/manifest.json)
  for the pinned identity before publication. Only explicit
  `visibility: "private"` passes. The schema treats an absent field as
  public. Block publication if the manifest is unavailable. A failed
  anonymous request can also reflect a network or lookup error.
- **Offline manifest check**. The [validator](src/tangled/manifest.blood)
  reads a bounded `com.atproto.repo.getRecord` response under the job lock.
  Match the exact `at://REPO_DID/org.tangled.repo.manifest/self` URI,
  record type, declared owner DID and private visibility. A rename keeps
  the [repository DID](https://tangled.org/docs/reference/identifiers/).
  A transfer breaks the owner pin. The CID check only validates its shape.
  The file provides no evidence of provenance, knot identity or freshness.
  Never use the offline result to authorize a write.
- **Live manifest access**. In CLI 0.1.0 the
  [Git helper](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/cli/src/commands/git.rs)
  requests a push token. The [knot reader](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/knot2/crates/knot-xrpc/src/lib.rs)
  checks the requested XRPC method. The [CLI API command](https://tangled.org/tangled.org/core/blob/cli-v0.1.0/cli/src/commands/api.rs)
  sends a plain appview request. Establish an authenticated direct
  `getRecord` path before relying on live visibility. Never repurpose
  the Git token or read the CLI's OAuth files.
- **Renewal**. The 0.1.0 helper requests a 240-second Git token. A later
  successful invocation can demonstrate repeated access while the underlying
  OAuth session is still valid. Test OAuth renewal independently.
  According to `tangled auth status --help`, status refreshes sessions when
  needed. Under the same HOME and account, test helper access across expiry
  and restart, then test explicit status refresh separately. Check the pinned
  account, suppress raw output and bound both operations. On revocation or
  failed renewal stop remote writes, continue local backups and request
  interactive re-login. No stored account password or unattended login loop.
- **Isolation**. Use protected credential files or service credentials and
  host-scoped [Git helpers](https://git-scm.com/docs/gitcredentials).
  Give each child only its required environment. Disable prompts, inherited
  helpers, URL rewrites, hooks, tracing and unapproved transports. Use trusted
  binaries, explicit argument vectors and validated full refs. Never check
  out or execute fetched code. Keep secrets out of arguments, repository
  URLs, config JSON, logs and crash reports. Treat the Discord URL as a secret.
- **HTTP**. Blood's [maintainers](https://github.com/anomalyco/blood#readme)
  warn against production use of its current TLS and cryptography. The
  [loopback tests](tests/github/http_tests.blood) use Blood's standard TCP service for
  the fixture and [system curl](https://curl.se/docs/manpage.html) for the
  client. This avoids adding Blood's separate HTTP package while evaluating
  the proposed transport. Native Git handles Git HTTPS.

The [GitHub adapter](src/github/github_http.blood) uses system curl with default
certificate and hostname verification, HTTPS only, no redirects, a fixed
API origin and an isolated environment. The authorization header goes
through stdin. Pagination links supply only validated page numbers.
Check [the authenticated account](https://docs.github.com/en/rest/users/users#get-the-authenticated-user)
first. Stop at 100 pages of 100 repositories. Bound each request to 15
seconds in curl and 17 seconds in Blood. Reject invalid UTF-8, bodies over
4 MiB and curl status plus header JSON over 64 KiB. Discard the whole
inventory on error. Pagination cannot guarantee a consistent point in
time across concurrent renames and transfers. The deployment host passed
local certificate checks and followed GitHub's live Link headers. Compare
the resulting inventory against independently recorded IDs to check coverage.
A Discord webhook needs a separate design for keeping its entire URL private.

### Manual GitHub capture

[`backup-github`](src/github/github_fetch.blood) locks the config and storage root,
reads the token file once and supplies that token to curl and Git. Discovery
checks the login and the planner checks the requested ID. Before and after Git transfer,
`GET /repos/OWNER/NAME` must match the inventory ID, name, owner and visibility.
The default branch must remain stable and exist for a nonempty ref set.
These checks detect changes across requests but cannot guarantee an atomic
view of GitHub.

Construct the HTTPS Git URL from validated components. Ignore advertised
clone URLs. Only a fresh private bare repository with an empty template runs
credentialed Git. Use a URL-scoped Basic header supplied by
[`--config-env`](https://git-scm.com/docs/git).
This keeps the credential out of arguments and persistent Git config.
Processes with permission to inspect Git's environment can recover it.
Isolate the service UID and keep environment dumps and core files disabled.
Disable redirects, proxies, helpers, prompts and inherited Git configuration.

Compare native Git's branch and tag listings before and after the fetch
with the staged refs. Check object integrity before handing the result to
local capture. The store at `storage_root/ID` binds to `github:ID:OWNER/NAME`.
A failed network step leaves it untouched. Each Git command has a 120-second
limit. The initial space check only rejects zero available bytes. Check the
mount and budget separately. Normal exits remove staging. After a hard kill,
review any private `.fetch-*` directories with Chromie stopped. They are
never reused as backups.

## Local implementation

Each explicit source has its own private store. `source` records its
canonical path, `run.lock` serializes backup and restore, and `repo.git`
holds the bare object store. This assumes trusted directories and local
Git configuration. Path equality cannot detect a different repository
installed at the same location.

[Snapshot capture](src/backup/snapshot.blood) stages the JSON manifest as a Git blob.
One `update-ref --stdin` transaction creates its numbered ref under
`refs/chromie/snapshots/`, creates the matching `refs/history/<number>/`
refs, advances safe tips and `refs/chromie/latest`, and drops only that
run's temporary incoming refs. The manifest contains the observed and
accepted maps, symbolic HEAD, format, time and review flags. Old numbers
remain available. Unchanged observations reuse the latest number.

The next run checks the latest manifest against history and accepted refs.
It stops on a mismatch. Failed attempts may leave isolated incoming refs
that require inspection. After verification, `last-verified.json` records
the snapshot number and check time. Failure to write it returns an error.
Retrying can refresh it without changing Git history. The checkpoint is
advisory. The numbered manifests and their refs drive [restoration](src/backup/restore.blood).

Use trusted, self-contained repositories. The current implementation rejects
shallow stores, alternates, linked worktrees and promisor pack markers.
Git commands have a 120-second deadline. Ref listings and manifests must
fit in 8 MiB each. The source's symbolic HEAD is recorded even if unborn.
Manual edits, power loss and disk damage can still require intervention.
Use a separate copy for independent recovery.

### Local audits

Both audits take the existing lock without creating files or contacting
the source. Status checks the latest manifest and the primary's recorded
checkpoints. The pinned Blood filesystem service exposes no free-space
query, so status runs GNU `df` against the repository filesystem under
a five-second deadline. Available bytes alone cannot confirm the mount
or predict the space needed by the next capture.

Full verification checks object integrity and replays the promotion rules
in snapshot order. It checks the historical refs against each manifest,
including frozen snapshots. Passing a secondary path also checks its refs,
objects and manifest against the primary's last confirmation. Pending
publication must be reconciled first. Neither check proves authenticity
against an attacker able to rewrite the entire store. Full verification
launches multiple Git commands per snapshot and limits each ref listing
to 8 MiB. Measure it separately from hourly capture.

### Local replication

The [replication command](src/backup/replica.blood) accepts a fresh absolute path
outside the source and primary store. Use trusted private directories and
give Chromie exclusive write access. It locks the primary and secondary
in that order. The primary's `replica.json` binds the path and records the
confirmed and pending snapshot numbers. The secondary's `confirmed.json`
holds its own verified time, exact accepted refs, HEAD and object format.
Protect both files as private metadata.

The sender checks both repositories, compares the replica to the last
confirmed baseline, and checks ancestry before any write. It records the
intended snapshot before sending explicit object IDs via `git push --atomic`.
Afterward it rereads the replica and requires full fsck before confirming.
If interrupted, retry with the same paths. An exact pending match can be
confirmed without resending. An unchanged baseline permits another attempt.
Anything else requires manual inspection. There is no force or non-atomic
fallback. Locks are advisory, so an outside writer can race the checks.

This validates local Git transport only. A replica and its manifest can both
be changed by the same account. Keep an independent copy of trusted manifests.

### Local batch execution

The [local runner](src/local/batch.blood) takes a nonblocking lock on the Linux
root directory inode before reading the job list (up to 1 MiB). Keep
the root mounted and stable. Replacing the list preserves the lock.
The runner validates the full list before processing any jobs. For each
positive, unique ID it locks the existing primary through capture and
replication. Single-store commands contend on this same store lock.
There is no automatic enrollment, mount detection or path rebinding.

Check available space on each copy before updating it. A secondary
failure cannot block the primary checkpoint. Every job emits a result
with the run start time, ID, stage, elapsed milliseconds, review flags
and an optional error code. Zero checkpoint or replica values indicate
no successful update to that copy in this invocation. Use status for the
last recorded times. An output failure stops the batch and leaves any
completed writes intact.

The optional [alert log](src/local/alerts.blood) compares each affected ID's stage,
error code and review flags with the last successful log entry. A change
emits aggregate counts, even when the number of affected IDs stays the same.
One job can contribute to multiple counters. The log layer receives only
these counts. Its acknowledgement is stored atomically after output.
Interruption between output and acknowledgement can cause a duplicate.
Dry runs and ordinary captures leave this state alone. A future live
receiver will need its own acknowledgement file.

## One repository, one run

1. **Capture**. Open a self-contained bare store with no alternates or shallow
   history. Recheck source identity around the fetch. Use [git fetch](https://git-scm.com/docs/git-fetch)
   with atomic updates, no automatic tags or submodule recursion and explicit
   head and tag refspecs into a fresh `refs/incoming/<run>/{heads,tags}/…`
   namespace. Never fetch directly into accepted refs. Compare against the
   observed inventory. Retry a racing source later. Reject truncated output,
   incomplete transfers, missing objects and failed `git fsck --full`.
2. **Record**. Save a durable manifest with ID, observation time, unique run
   ID, object format, default branch and exact full ref names and object IDs.
   Create write-once `refs/history/<run>/{heads,tags}/…` pointing to those
   objects. These refs keep old objects reachable through garbage collection.
   Reuse identical snapshots and record successful check times separately.
   Preserve empty observations explicitly. Integrity proves connectivity,
   not that commits are trustworthy.
3. **Decide**. Compare the verified map to accepted `refs/heads/*` and
   `refs/tags/*`. Check branch ancestry with `git merge-base --is-ancestor`.
   Distinguish a negative result from a command error. Compare tags by their
   own object IDs, never just peeled commit IDs.

   | Observation | Local decision |
   | --- | --- |
   | Unchanged | Leave the ref alone |
   | New branch or tag | Create if the name is free |
   | Branch descends from accepted tip | Fast-forward |
   | Source ref absent | Retain accepted ref and report disappearance |
   | Branch rewound or divergent, tag moved, or namespace conflict | Keep snapshot for review, freeze promotion for this repository |
   | Source unavailable or verification failed | Keep previous verified state, report failure |

4. **Commit locally**. Use a [git update-ref --stdin](https://git-scm.com/docs/git-update-ref)
   transaction with create-only history refs and expected old IDs for accepted
   updates. Stage the manifest first. Mark complete only after rereading refs
   and verifying the manifest. On restart reconcile pending records with refs
   before proceeding. Quarantine mismatches and retain earlier snapshots.
   Never assume Git, files and network share a transaction. Clean up only
   disposable incoming refs after reconciliation. No automatic history expiry.
5. **Replicate**. Compare Tangled's advertised refs with the last confirmed
   remote map and accepted tips. Require approval of an existing baseline.
   Stop on unexplained remote changes, missing previously confirmed refs,
   mismatched tags or unproven ancestry. Send only explicit creations and
   fast-forwards using [git push --atomic](https://git-scm.com/docs/git-push).
   No force, deletion, pruning, mirror or private namespaces. Fail closed if
   atomic push is unsupported. Reread and compare exact refs before advancing
   the remote checkpoint. If the reply was lost, reconcile the recorded
   intended map on the next run before retrying. Never roll back a verified
   local capture because the remote failed.

## Checkpoint and lock files

Keep `run.lock` separate from replaceable state. Replacing a locked file
would let another process lock its new inode. In a trusted private directory,
open the lock with `ReadWriteCreateNoFollow` and mode `0600`. Check the open
descriptor for a regular file, one link and no group or other access. Take
`ExclusiveNonBlocking` and hold the descriptor until all work ends. Treat
`WouldBlock` as contention and other failures as unsafe setup. Never unlink
the lock to recover from a crash. The kernel releases it on last close.
The final-component check assumes trusted ancestors and a verified mount.

For checkpoints, the [Linux probe](tests/backup/storage_tests.blood) stages a private
sibling with `std.sys.AtomicFile` and calls `commit_durable_staged` with
`.Stable`. A failed rename leaves the prior checkpoint intact. If the parent
directory flush fails after rename, the replacement is visible but may not
survive a crash. Stop processing that repository and reconcile its checkpoint
with verified manifests and refs before retrying. Never treat leftover
staging files as committed state.

## Operations and failure handling

Use the same one-shot executable manually and from an hourly persistent
systemd timer. Run as a dedicated unprivileged user with restrictive umask,
persistent private state and bounded CPU, disk and runtime. Apply finite
command, HTTP and run deadlines. Verify descendant cleanup before releasing
the lock. Retry only transient reads with bounded backoff within budget,
respect rate limits and defer ambiguous writes to reconciliation.

Continue after isolated repository failures. Stop on unsafe global state.
Emit JSON lines with run ID, opaque repository ID, stage, outcome, duration,
safe error code and last verified timestamps. Never serialize subprocess
errors directly. Send only deduplicated, sanitized actionable summaries to
Discord after opt-in. Record notification failure separately. Monitor stale
success externally since a stopped timer cannot report itself.

Proposed exit codes are 0 for a clean run, 2 for incomplete coverage or
action required, 3 for fatal setup or inventory failure and 4 for lock
contention before processing. Fatal errors take precedence. Dry runs
label all results as plans and never count as verified backups.

## Recovery drill

### Respond to an incident

1. Pause the timer and any manual writers. Preserve the source, primary,
   replica, checkpoints and logs separately. If compromise is suspected,
   isolate the host and revoke exposed provider credentials from a trusted
   machine. Keep suspect stores offline. Treat their Git configuration as
   untrusted and use an isolated recovery host without credentials.
2. Identify the affected ID, last successful capture and last confirmed
   replica. Review the event stage and any `frozen` or `missing` flags.
   Preserve pending pushes for reconciliation. Never clear state to make
   an error disappear. When a disk fills, add capacity and preserve all
   historical refs.
3. Use a trusted, consistent copy of the whole primary store. Run
   `chromie verify-local STORE` without the optional replica path if the
   original mounts are unavailable. Compare against independently held
   records. A clean integrity scan can include harmful commits.
4. Run `chromie restore-local STORE NUMBER NEW_TARGET` for a known good
   observation. With only the secondary, use
   `chromie restore-replica REPLICA NEW_TARGET` and inspect earlier commits
   reachable from its accepted refs. Check expected object IDs, tags and
   representative files before choosing what to recover. Preserve both
   histories if they diverged.
5. Resolve the underlying issue and replace compromised credentials before
   resuming. Recheck the enrolled paths, preview the batch and review the
   first manual capture and replica verification. Recovery never authorizes
   publishing or rewriting a source or replica.

Retain every distinct observation. Take independent, versioned copies
while writers are stopped, including each store's complete bare repository,
lock file, binding and checkpoints. Preserve the replica with its own
manifest. Keep credentials out of the archive. Test a restored copy in
isolation before relying on that storage.

### Inspect a manual Git restoration

Stop scheduled writes and preserve the originals. Pick a trusted manifest
from before the incident, using an independent copy when compromise is
suspected. In a fresh private directory, set `format` and `run` to the object
format and run ID from the manifest. Set `store` to the absolute path of the
local bare backup. Restore into a new repository.

```sh
git init --bare --object-format="$format" recovered.git
git -C recovered.git fetch --no-tags "$store" \
  "refs/history/$run/heads/*:refs/heads/*" \
  "refs/history/$run/tags/*:refs/tags/*"
git -C recovered.git fsck --full
git -C recovered.git for-each-ref --format='%(refname) %(objectname)' refs/heads refs/tags
```

For Tangled alone use the verified private URL and scoped read helper in a
fresh repository, replacing the source patterns with `refs/heads/*` and
`refs/tags/*`. Compare against the last confirmed remote manifest. Only
reachable objects and retained remote refs are assured. Without a trusted
manifest report completeness as unknown. Compare every name and ID, set HEAD
to a verified branch, then inspect representative files in isolation before
resuming development. Never push a restoration automatically.

## Decisions for review

- Where should the independent copy live, and how much history can it retain?
  Start with no automated expiry and alert before storage runs low.
- Should a rewrite freeze the whole repository or just the affected refs?
  The proposal freezes promotion together while continuing local snapshots.
