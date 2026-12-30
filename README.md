# Chromie

Chromie is a personal Git backup utility in [Blood](https://blood-lang.org/),
named after the Bronze Dragonflight's time traveler. The goal is one hourly
Linux job that backs up Git repositories already on the homelab and
updates explicitly mapped private Tangled repositories.

**Chromie can scan, back up, replicate and restore local Git repositories.**
Local commands need no GitHub account or token. They capture committed local
branches and tags as they exist on disk. Changes on other machines need to
reach those local refs before Chromie can protect them. Remote-tracking
branches and uncommitted files are outside the snapshot.

Hourly systemd examples cover local jobs only. Automated Tangled replication
and Discord delivery are still planned. The optional GitHub inventory commands are
separate experiments. Running without arguments checks Git's version.
Keep an independent backup while testing.

## Set up dual pushes for a folder

Run this as the developer who uses Git. Start with an offline inventory
from the current directory or a selected folder.

```sh
chromie setup-dual-push --depth 2
chromie setup-dual-push ~/projects --depth 3
```

The starting folder is depth 0. The default depth of 1 includes its
immediate children. Depth 2 also finds `~/projects/group/repo` when starting
at `~/projects`. Use 0 through 32. The scan stops at repository boundaries.
It skips hidden child directories, symlinks, bare repositories and linked
worktrees. Counts stay anonymous. No configuration means inventory only.

For selected checkouts, put a [JSON mapping](examples/dual-push.json) in a
private directory outside all repositories. Use mode 0700 for the directory
and 0600 for the file. Give each checkout a unique numeric ID, canonical
absolute path, exact GitHub `owner/name` and direct Tangled repository DID
URL. Use one file per account. Independently verify the destination owner,
DID and private setting in Tangled before setting its `private_verified` to
`true`. This is your confirmation. Chromie cannot yet verify live visibility.

```sh
config="$HOME/.config/chromie/dual-push.json"
chromie setup-dual-push ~/projects --depth 2 --config "$config" --dry-run
chromie setup-dual-push ~/projects --depth 2 --config "$config" --apply
```

The preview is the default. It prints counts and decisions by ID. Only
`--apply` contacts the mapped knot, using the developer's existing Tangled
CLI login. It checks access, compatible Git object formats and whether
the existing remote main can fast-forward. A new empty destination is OK.
Setup never creates a remote repository, fetches objects or pushes.

Each eligible checkout needs a local `main` tracking `origin/main` and one
matching GitHub fetch and push URL. The command adds a local Git include
pointing to `dual-ID.gitconfig` beside your mapping. Keep this file private
and in place. Existing managed settings are recognized on rerun. Conflicting
settings require review. Unlisted and out-of-scope repositories stay untouched.

Git URL rewrites are fine when the effective fetch and push URLs for
`origin`, `both` and `tangled` still match exactly. A redirect reports
`conflict` or `origin_mismatch`. Rerun the preview after changing Git
settings. Chromie checks routes during setup, not during later pushes.

After setup, plain `git push` on `main` sends that branch to GitHub and
Tangled. Pulls still use GitHub. Other branches keep their existing behavior.
Use `git push origin main` or `git push tangled main` for one host. A push to
two hosts can succeed on just one. Check both before retrying.

After both hosts accept a push, your prompt may still say `ahead`. Git
pushes through `both`, while the prompt compares `main` to the cached
`origin/main`. Run `git fetch --no-tags origin main` to refresh GitHub's
tracking ref, then `git status -sb`. This leaves your working tree alone
and only checks GitHub. Repeating the dual push won't refresh `origin/main`.

To undo setup, run the following inside that checkout with its actual ID.

```sh
git config --local --fixed-value --unset include.path "$HOME/.config/chromie/dual-1.gitconfig"
```

Exit 2 flags a checkout or scan that needs review. Siblings still run.
Exit 3 means invalid setup or output failure. Exit 4 means the private
configuration directory is busy.

## Push main to both hosts

Run these commands inside a mapped checkout, including from a subdirectory.
The first previews local settings offline. **The second publishes committed
history to both hosts.** Verify the Tangled owner, DID and private visibility
before using it. Chromie relies on your `private_verified` confirmation.

```sh
chromie push --dry-run
chromie push
```

The default mapping is `~/.config/chromie/dual-push.json`. Pass
`--config FILE` to select another. The checkout must be on `main` tracking
`origin/main`, with the matching `origin`, `tangled` and `both` routes from
[setup](#set-up-dual-push-for-a-folder). Earlier manually configured
checkouts also require an explicit mapping. No alias is needed.

Chromie sends one commit to GitHub first. A confirmed GitHub push refreshes
`origin/main` without fetching. Chromie then checks Tangled access, format
and ancestry and sends the same commit. Only `main` is pushed. Use a known
SSH host key and default key or agent for GitHub SSH, or a noninteractive
Git credential helper for GitHub HTTPS. Tangled uses its CLI login.
The isolated sender skips checkout hooks, including Git LFS uploads.
Run any required project checks separately.

The JSON result reports each host independently. Exit 0 means both pushes
and the tracking update succeeded, or the offline preview passed. Exit 2
means review is needed. If GitHub is unconfirmed, Tangled is skipped.
If only Tangled failed, GitHub stays updated. Resolve the cause and rerun
`chromie push` after checking the current commit. An unchanged host reports
`up_to_date`. For a history mismatch, compare both histories before retrying.
Exit 3 indicates a setup or execution error and exit 4 a busy directory.
Plain `git push` retains the behavior described above.

## Scan a local repository directory

Run `chromie scan-local SOURCES` with the canonical absolute path to a
trusted directory containing repositories. It checks immediate children,
including ordinary working copies and bare repositories. It prints counts
only. It never fetches, enrolls a source, chooses a destination or writes
to a repository.

If you already have a [local job list](#run-several-local-backups), run
`chromie scan-local SOURCES ROOT` to compare it against the same directory.
`unlisted` counts discovered repositories absent from `ROOT/jobs.json`.
`unmatched` counts jobs whose source was not found, including jobs outside
that directory. Both fields are null without a job list. Matching checks
paths only. Use `verify-local` to check a backup's integrity.

Exit 2 flags a mismatch, skipped symlinks or unsupported entries such as
linked worktrees, detached HEADs and invalid filenames. Exit 3 indicates
a setup or output failure. Keep backup stores outside the source directory.

## Plan local coverage

Use `chromie plan-local ROOT` to check a version 2 `ROOT/jobs.json` before
enrolling or running jobs. Keep the root private (0700) and the file private
(0600) outside the checkout. Start with the [synthetic example](examples/local-jobs.json).

- Set `selection.sources` to the directory to scan one level deep. List
  each job in `repositories` with a stable positive ID and its absolute
  source path. An extra repository elsewhere goes in the same list. Chromie
  checks that path directly without scanning its siblings.
- Use `selection.exclude` for exact paths to skip. It applies to planning,
  local capture and replication, including mapped jobs.
- Leave `selection.mappings` empty for local backups only. For each intended
  Tangled copy, pin the job ID, exact source path and direct repository DID
  URL. The example plans a second copy for job 1 and keeps job 2 local.
  Local jobs never publish to Tangled. The planner cannot prove privacy.

The offline plan prints IDs, decisions and counts. Exit 2 means review is
needed. Check for unlisted repositories, skipped links, unsupported sources,
unavailable jobs or a store bound to a different source. For a new job,
`needs_enrollment` means the store is missing. Confirm the intended storage
is mounted before [enrolling it](#run-several-local-backups). Exit 3 means
invalid setup or output failure. Exit 4 means the storage root is busy.
Planning never creates stores or changes the job list.

## Check a Tangled manifest offline

`chromie check-tangled-manifest ROOT ID RECORD` compares a saved
[`getRecord` response](examples/tangled-manifest.json) with a non-excluded
version 2 job. Pin the owner's account DID as `owner_did` on that mapping.
Existing mappings without it still work for local planning and backups.
Use the synthetic files to try the check without a login or a network call.

```sh
(
  set -eu
  umask 077
  root=$(mktemp -d /tmp/chromie-manifest.XXXXXXXX)
  trap 'rm -f -- "$root/jobs.json"; rmdir -- "$root"' EXIT
  cp examples/local-jobs.json "$root/jobs.json"
  ./chromie check-tangled-manifest "$root" 1 examples/tangled-manifest.json
)
```

Exit 0 means the supplied record matches the repository DID, owner and
explicit private visibility. Exit 2 means a mismatch or invalid JSON.
Exit 3 indicates a setup, file or output error. Exit 4 means the root is busy.
The record must be a regular UTF-8 file up to 64 KiB. A file can be stale
or forged. **Publication stays disabled even on a match.**

## Check a Tangled destination manually

For an authorized read-only check after OAuth login as the dedicated
`chromie` account, run `bash scripts/check-tangled-read.sh HANDLE` from
the checkout. Enter the repository DID at the hidden prompt. This check
supports only `knot1.tangled.sh`. Verify the DID and private visibility in
the owner's settings separately. Never enter an OAuth callback or token.

The [script](scripts/check-tangled-read.sh) uses sudo to run Git in a
temporary bare repository. It tries `ls-remote` without credentials first.
If that fails, Git can request a short-lived, push-capable token from the
Tangled CLI for a read. The CLI can refresh its session. No refs or
credentials are printed. No persistent Git settings are changed.

| Result | Meaning |
| --- | --- |
| `authenticated_read` | Git requested and accepted credentials and listed refs successfully. |
| `anonymous_readable` | Stop and check visibility. No helper was used. |
| `no_credential_request` | Git failed before invoking the helper. Check connectivity and the target. |
| `helper_read_failed` | Git requested credentials but the read failed. Check login, access and the target. |
| `inconclusive` | Could not confirm both the credential exchange and the requested result. |

To compare object formats before an initial push, run
`bash scripts/check-tangled-read.sh HANDLE --format`. The authenticated
[Git helper listing](https://git-scm.com/docs/gitremote-helpers) reports
`object_format=sha1` or `object_format=sha256` even for an empty repository.
Compare with `git rev-parse --show-object-format` in the local repository.
Stop if the formats differ or the check fails. A match says nothing about
private visibility or write permission. The check never pushes.

To check repeated access, run `bash scripts/check-tangled-read.sh HANDLE --repeat`.
After the first authenticated read, the script waits five minutes, then
repeats both probes in a fresh bare repository under the same service account.
It stops on the first failure. Only two successful checks produce
`repeat_read_ok`. Leave the terminal open and avoid running `tangled auth status`
in between, since that command can refresh the session.

Five minutes exceeds the Git token lifetime requested by Tangled CLI 0.1.0.
The longer-lived OAuth session may still be valid throughout the check.
Even a successful authenticated read cannot establish repository ownership,
private visibility or permission to publish.

## Try a local recovery drill

Build the binary first. This example uses only a disposable source and
private storage, with no credentials or provider access.

```sh
(
  set -eu
  umask 077
  root=$(mktemp -d)
  root=$(realpath "$root")
  export HOME="$root" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0
  git init --template= -b main "$root/source"
  echo original > "$root/source/sample.txt"
  git -C "$root/source" add sample.txt
  git -C "$root/source" -c user.name=Fixture -c user.email=fixture@example.invalid commit -m first
  ./chromie backup-local "$root/source" "$root/store"
  ./chromie replicate-local "$root/store" "$root/secondary"
  ./chromie status-local "$root/store"
  ./chromie verify-local "$root/store" "$root/secondary"
  mv "$root/source" "$root/offline"
  ./chromie restore-local "$root/store" 1 "$root/restored.git"
  mv "$root/store" "$root/unavailable"
  ./chromie restore-replica "$root/secondary" "$root/second-restore.git"
  git -C "$root/second-restore.git" fsck --full
  git -C "$root/restored.git" fsck --full
  git -C "$root/restored.git" show HEAD:sample.txt
)
```

The final command should print `original`. The drill leaves the temporary
directory in place. To list available numbers in a store, run
`git -C "$store/repo.git" for-each-ref --format='%(refname:strip=3)' refs/chromie/snapshots/`.

- `backup-local SOURCE STORE` takes separate canonical absolute paths.
  Use a trusted local repository with symbolic HEAD and a new or empty
  private directory (mode 0700). Reuse the same paths for subsequent runs.
  The store binds to the source path. This command works independently of
  the offline config and never pushes. Only committed branches and tags are
  captured. Uncommitted work, LFS payloads and submodule repositories are
  outside the snapshot.
- `restore-local STORE NUMBER TARGET` restores the exact observed snapshot
  into a new bare repository. The target must not exist. A frozen snapshot
  may contain suspect history, so choose a trusted number. Use the result
  only after successful exit. A failed restore may leave a partial directory.
- `replicate-local STORE REPLICA` binds one new private directory to a
  store and pushes accepted branches and tags to its bare repository.
  Supply the same absolute path on every run. Only local file transport
  is enabled. Run after local capture so a replica outage cannot block it.
- `restore-replica REPLICA TARGET` recovers the latest confirmed accepted
  refs into a new bare repository using only the replica and its
  `confirmed.json`. Keep that file with the replica. Historical snapshot
  numbers are recoverable from the primary store only.
- `status-local STORE [MIN_FREE_BYTES]` checks the latest snapshot, recorded
  replica progress and primary free space. It works with the source and
  replica offline. It flags missing or future checkpoints, two hours without
  verification, replica lag, frozen or missing refs, a full filesystem or
  free bytes below the optional minimum. Review exits 2. Timestamps are
  Unix nanoseconds. Zero means no matching checkpoint. This command needs
  GNU `/usr/bin/df` on Linux and does not run an object integrity scan.
- `verify-local STORE [REPLICA]` runs a full Git object check and verifies
  every numbered manifest, historical ref map and promotion decision. Pass
  the bound replica path to check the secondary against its last confirmed
  snapshot too. `replica_verified` is zero when omitted. Leftover incoming
  refs require review. A valid older replica can still be behind. Use
  `status-local` for freshness. Neither command updates checkpoints.
- Exit 0 means success. Backup exit 2 means a snapshot needs review.
  `frozen` flags blocked promotion and `missing` flags retained refs absent
  from the source. Exit 3 means failure and 4 means lock contention.

## Run several local backups

`run-local ROOT [--dry-run | --log-alerts]` reads `ROOT/jobs.json` and processes each
enrolled, non-excluded repository in order. Use a trusted, existing directory
(0700) and a private file (0600) outside the checkout. Version 2 supports
[local selection](#plan-local-coverage). Version 1 still runs without a
selection policy. For example,

```json
{
  "version": 1,
  "min_free_bytes": 1073741824,
  "repositories": [
    {"id": 42, "source": "/srv/sources/project", "replica": "/srv/replicas/42"},
    {"id": 87, "source": "/srv/sources/other"}
  ]
}
```

First use `backup-local SOURCE ROOT/ID` for each job and
`replicate-local ROOT/ID REPLICA` for any secondary. Use distinct,
non-nested absolute paths for the root, sources and replicas. Include
every bound replica. The batch will never create missing stores.

Run `./chromie run-local /srv/stores --dry-run` to check the current
copies and compare source refs without fetching or writing. Replace
`/srv/stores` with your root. The preview reports existing snapshot flags
and whether the source changed. Ancestry and promotion of new objects
remain unknown until capture. Omit `--dry-run` to update the backups.

Each stdout line is a JSON result for one processed ID. Exit 2 means at least one
job needs review. Later jobs still run. Exit 3 means setup or output
failed and 4 means a competing batch holds the root lock. A replica
failure leaves the primary snapshot available. Retry with the same paths.

`--log-alerts` runs the backups and writes a counts-only JSON summary to
stderr when the set of issues changes. An affected count of zero means
the current job list is clear. Repeats still exit 2. The runner saves
the last reported issues in `ROOT/log-alerts.json`. A failed summary or
state write exits 3 after the backup work. No webhook is contacted.

See [DESIGN.md](DESIGN.md) for failure semantics and [ROADMAP.md](ROADMAP.md)
for remaining validation.

### Hourly local run

The [service](systemd/chromie-local.service) and [timer](systemd/chromie-local.timer)
are examples for Linux. They assume a dedicated `chromie` user and group,
`/usr/local/bin/chromie`, read-only sources under `/srv/chromie/sources`
and private writable roots `/srv/chromie/stores` and `/srv/chromie/replicas`.
The service has no external network access. It treats any nonzero exit
as a failed run so review conditions are visible in the journal.

The timer runs hourly in UTC and requests one catch-up after downtime
using [Persistent](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html#Persistent=).
A catch-up cannot recover transient refs that vanished between observations.
The service has a 50-minute deadline. Measure actual runs before choosing
a production deadline. No units are installed by building or testing.

To validate the examples without starting them, build the binary and run

```sh
units=$(mktemp -d)
sed "s|^ExecStart=/usr/local/bin/chromie |ExecStart=$PWD/chromie |" \
  systemd/chromie-local.service > "$units/chromie-local.service"
cp systemd/chromie-local.timer "$units/"
systemd-analyze verify --generators=no --man=no "$units"/chromie-local.*
systemd-analyze calendar --iterations=3 '*-*-* *:00:00 UTC'
```

### Rehearse a scheduled recovery

Build `./chromie` first. On Ubuntu 24.04, run
`./scripts/drill-systemd.sh --user` to test scheduling with your user
manager. This mode omits the service account and filesystem sandbox.

For the system sandbox, use a dedicated account. On a new host, run the
following **once** if the `chromie` user and group are both absent. The
account persists after the drill. Its home is reserved for future state.

```sh
sudo useradd --system --user-group --no-create-home \
  --home-dir /var/lib/chromie --shell /usr/sbin/nologin chromie
```

Review the [drill](scripts/drill-systemd.sh) and units first. From a trusted
checkout, run `sudo -v && ./scripts/drill-systemd.sh --system` in one terminal.
The script uses sudo to stage a temporary binary under `/srv`, run synthetic
fixtures as `chromie` and manage uniquely named runtime units. The service
checks that sources are read-only, both stores are writable, the capability
bounding set is empty and privilege escalation is disabled.

Both modes expect one failed activation with the source offline. They
check the old checkpoint, run one scheduled backup, stop the timer across
a second UTC event and restart it to test persistent catch-up. Both copies
must restore independently and pass `git fsck --full`. The script removes
the fixtures, runtime units and timer stamp on exit. Journal entries remain.
No unit is enabled. Reboot recovery requires a separate test.

## Try an optional GitHub inventory plan

After building the binary, try the [version 2 policy](examples/selective.json)
against the synthetic inventory.

```sh
./chromie check-config examples/selective.json
./chromie plan examples/selective.json examples/inventory.json
```

Both commands exit 0. The plan shows all three policies.

| ID | Action | Reason |
| --- | --- | --- |
| 42 | `local_and_tangled` | An explicit mapping matches the ID and exact name. |
| 51 | `excluded` | The exclusion skips both copies. |
| 87 | `local_only` | A newly discovered project defaults to local backup. |

For local-only coverage of every visible owned repository, use version 2,
omit `include` and set both `exclude` and `mappings` to empty arrays. To
limit coverage, list full names in `include`. An empty `include` selects
nothing. Exclusions always win. Review any existing rules before switching
versions because the default for unmapped repositories changes.

These are dry-run decisions. Neither planner fetches Git objects, enrolls
local jobs or writes to Tangled. The plan prints one JSON object sorted by
numeric ID. IDs are decimal strings so consumers can preserve their full
precision. Names, paths and destinations stay out of the output. Treat IDs
as private metadata.

| Exit | Meaning for offline commands |
| --- | --- |
| 0 | Configuration valid or plan needs no review |
| 2 | Review a missing or renamed mapping, reused name or version 1 unmapped repository |
| 3 | Invalid arguments, input or output failure. Discard any output |
| 4 | Another process holds the configuration lock |

The [version 1 example](examples/config.json) keeps the original behavior.
Running `./chromie plan examples/config.json examples/inventory.json` exits
2 with `would_backup`, `excluded` and `unmapped` respectively.
See the [configuration schema](DESIGN.md#provider-configuration). Only use
synthetic data in this checkout. A plan cannot verify destination privacy.

## GitHub discovery preview

`plan-github CONFIG TOKEN_FILE` contacts GitHub. Reserve it for an authorized
read-only check. It uses the same plan format and exit codes as `plan`.
Keep both files outside the checkout in a trusted directory. Use a regular
mode 0600 file containing only a fine-grained token, optionally followed by
one newline. Never pass the token itself. Planning alone needs Metadata
read access. The same token file works for both commands when it also has
Contents read access.
For a version 1 discovery check, set `include`, `exclude` and `mappings` to
empty arrays. Every visible owned repository then appears as `unmapped`.
Exit 2 is expected for a nonempty inventory. No repository content is fetched.
Compare the result to an independent inventory before trusting coverage.
Repositories hidden from the token can be absent even on success.

## Manual GitHub backup preview

`chromie backup-github CONFIG ID TOKEN_FILE` contacts GitHub
and writes one local backup. Reserve it for an authorized read-only provider
check. Use the decimal repository ID from a version 2 plan. Chromie repeats
discovery and accepts only `local_only` or `local_and_tangled` for that ID.
Neither action contacts Tangled.

- Use an existing, private (0700), canonical absolute `storage_root` on the
  intended filesystem. Keep configuration, credentials and storage outside
  the checkout. Allow space for a full temporary fetch on every run.
- Use one [fine-grained GitHub token](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)
  for the configured owner. Grant only read access to Metadata and Contents.
  Choose **All repositories** for automatic coverage of current and future
  personal repositories, or select individual repositories to limit access.
  Chromie's exclusions and Tangled mappings do not restrict the token itself.
  Chromie cannot verify its scope or renew it. Rotate it before expiry.
- Use a dedicated Linux account and disable core dumps. The short-lived Git process
  environment contains a reversible credential. See [transport](DESIGN.md#credentials-and-transport).
- This preview captures branches and tags from SHA-1 repositories. It
  excludes LFS payloads and submodule contents. It does not enroll a job.
  A rename, inconsistent response or changed refs during fetch stops capture.

The output and exit codes match `backup-local`. Inspect the flags on exit 2.
Use `chromie verify-local STORAGE_ROOT/ID` and
`chromie restore-local STORAGE_ROOT/ID NUMBER TARGET` for offline recovery.

## Development

[Source](src/) and [tests](tests/) share the `chromie` namespace. Blood
discovers both trees from [package.blood](package.blood). Run commands from
the checkout root. Start at [main.blood](src/main.blood) for CLI dispatch.

- [local](src/local/) scans sources, plans coverage and runs batches.
- [backup](src/backup/) handles Git, snapshots, replication and recovery.
- [github](src/github/) contains the optional inventory and fetch workflow.
- [tangled](src/tangled/) checks destination identities and manifest records offline.
- [dual](src/dual/) previews and configures developer Git push routes.

Install Git at `/usr/bin/git`, Clang 16 or newer and the Blood version pinned in
`package.blood` (0.0.25). Check the [platform requirements](https://github.com/anomalyco/blood#readme).

On Ubuntu 24.04, run the [setup script](scripts/setup-dev.sh) as your
development user. The default check makes no changes. If Ubuntu packages
are missing, run `sudo -v` in the same terminal before installing.

```sh
./scripts/setup-dev.sh --check
./scripts/setup-dev.sh --install
```

Only missing Ubuntu packages use sudo. The script checks the tagged Blood
installer's SHA-256 before running it. The installer verifies the release
archive and installs under `~/.blood`. A fresh install links `blood` into
`~/.local/bin`. Add that directory to PATH if needed. Rerunning setup skips
a working pinned compiler. Setup never creates a service account or starts
a backup. When changing the toolchain pin, review the new installer and
update the version and digest in the script.

On other supported Linux hosts, review the installer before running it.

```sh
curl -fsSL https://blood-lang.org/install.sh -o install-blood.sh
sh install-blood.sh --version 0.0.25
export PATH="$HOME/.blood/bin:$PATH"
blood --version
```

The Linux subprocess tests use standard shell utilities and util-linux
`flock` to check that a timeout frees a descendant's lock. From the checkout,
compare the two runs with `/usr/bin/git --version`. Git ignores the native binary.

```sh
blood check
blood lint
blood test
blood run
blood build chromie.main -o ./chromie
./chromie
```

The [Git integration tests](tests/backup/git_tests.blood) create temporary repositories,
allow only local file transport and use synthetic identities. They check
atomic fetches, rejected ref transactions and restoration after the source
goes offline. Run them again without cached verdicts with
`BLOOD_NO_VERDICT_CACHE=1 blood test tests/backup/git_tests.blood`.

Run `BLOOD_NO_VERDICT_CACHE=1 blood test tests/backup/storage_tests.blood` to repeat the
[storage tests](tests/backup/storage_tests.blood). They use temporary files and a separate
lock holder. Blood service layers let the tests fail just the rename or the
directory flush while other operations use the real filesystem.

The [HTTP tests](tests/github/http_tests.blood) need permission to bind IPv4 loopback
and a system curl at `/usr/bin/curl` (tested with 8.5.0 and 8.24.0). Blood serves
synthetic responses on ephemeral ports. The GitHub adapter also uses curl.
Run `BLOOD_NO_VERDICT_CACHE=1 blood test tests/github/github_tests.blood` to exercise
the adapter locally. The `GitHub` service in [github.blood](src/github/github.blood)
lets tests substitute a scripted sequence of pages or interrupt a request
without access to credentials or a live provider.
The [fetch tests](tests/github/github_fetch_tests.blood) exercise native Git against
disposable repositories and check synthetic authentication on loopback.

## Reading the probe

In [main.blood](src/main.blood), the command builder has no host effects, so
its test can inspect arguments without launching Git. Blood's `needs` lists
the services a function uses. Its `fails` lists the errors it can propagate
with `?`. That distinction will let us substitute test services and handle
one repository's failure without abandoning the rest.

[process.blood](src/process.blood) uses `std.sys.run_bytes` to bound both output
streams. The probe accepts up to 4096 bytes per stream, decodes successful
stdout as UTF-8 and exits 1 on failure. Child diagnostics never appear in
the error message. Tests use fixed shell fixtures, while the probe runs
Git directly with a minimal environment and no interactive input.

Start with `blood guide`, `blood guide list` and `blood guide std`. Compare
`blood show std.sys.run_bytes std.sys.Command` with the
[official guide](https://github.com/anomalyco/blood/tree/dev/docs/guide).
Use the installed source for release-specific behavior. Follow
[AGENTS.md](AGENTS.md) and keep all integration tests local and disposable.
