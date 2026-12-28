# Chromie roadmap

The Git probe and subprocess checks are complete. Review [the design](DESIGN.md) before starting
the engine. Each milestone ends with reproducible tests, native execution
and a short record of limitations. Use synthetic data and disposable local
repositories unless a specific live operation has been authorized.

## 0. Git probe — complete

The pinned compiler checks, lints, tests and builds the package. Running the
binary prints Git's version. A unit test checks arguments and the five-second
budget.

## 1. Blood 0.0.25 feasibility — in progress

Step 1.1 passed on Linux. Native tests cover literal arguments, a restricted
environment, EOF on stdin, both capture limits, malformed stdout, sanitized
failures and timeouts. A descendant in the child's process group released
its lock after timeout. Detached processes remain outside that guarantee.
Writing to child stdin still needs a separate probe before ref transactions.
Next, exercise Git with disposable repositories.

Build small independent probes, one change at a time. The installed guides
and `blood show` identify these candidates. Passing requires observed
behavior on Linux, including the native build.

| Area | Experiment and exit criterion |
| --- | --- |
| Processes | Pass literal arguments, stdin and a restricted environment. Distinguish success, nonzero exit and spawn failure. Bound both streams and reject truncated or invalid data. |
| Timeouts | Expire a stalled child and a child with descendants. Verify elapsed bounds, process cleanup, lock release and a successful next run. Check the interaction of capture limits with deadlines. |
| JSON | Round-trip typed fixtures with `std.json`. Reject malformed, duplicate, unsafe or missing config fields. Tolerate extra API fields and preserve large numeric IDs exactly. |
| Filesystem | Use temporary directories, `std.sys.Fs.write` and `Fs.lock`. Prove contention across two processes, recovery after a killed writer and preservation of old state on failed replacement. |
| HTTP | Use a loopback fixture with fake credentials. Exercise pagination, 401, 403, 429, 5xx, redirects, stalled and oversized responses. Demonstrate bounded failure and no cross-origin credential forwarding. |
| Errors | Use typed failures to isolate one failed repository while processing the next. Check exit codes and scan all output for a planted secret, including native failure paths. |
| Testing | Replace services in deterministic Blood tests, then repeat critical cases against real temporary files and local Git. Show cleanup on failure and repeatability without personal Git settings or network access. |

**Decision before continuing.** Record pass, limitation or blocker for each
row. Reduce failures to minimal examples and check the pinned source before
adding dependencies. Review a production HTTPS transport with verified TLS,
private input and timeouts. Blood's own TLS is excluded from production
while its [upstream warning](https://github.com/anomalyco/blood#readme) applies.

## 2. Offline inventory and planning

- Parse synthetic JSON and paginated GitHub fixtures. Test private, archived,
  forked, excluded, unmapped, renamed, missing and reused names.
- Demonstrate deterministic decisions, collision rejection and no mutations
  on partial discovery. A dry run produces a redacted plan and leaves state
  unchanged. Two simultaneous invocations yield one lock winner.

## 3. Local backup and restore

- Use disposable Git sources to test empty repositories, multiple branches,
  lightweight and annotated tags, repeat runs and fast-forwards.
- Simulate deletion, force-push, moved tags, malicious fast-forwards,
  corruption, interruption and disk errors. Confirm old snapshots survive
  garbage collection and restart. Never promote incomplete state.
- Remove access to the source. Restore an earlier snapshot into a fresh
  repository. Require full fsck, identical ref maps and matching sample files.

## 4. Replication and recovery with local remotes

- Push only approved refs to a second disposable bare repository. Verify no
  internal refs escape. Exercise divergence, unsupported atomic push, object
  format mismatch, concurrent change, rejection and a lost acknowledgement.
- Prove safe retry, independent timestamps and continued local capture during
  remote failure. Restore using only the replica and its saved manifest.

## 5. Provider validation under separate authorization

- Verify read-only GitHub discovery and fetch, private coverage and token
  rotation. Compare the inventory against a known list.
- Verify direct repository-DID resolution, private visibility, object format,
  helper scope and bare Git access under the service account. Test expiry,
  restart, renewal and revocation without prompting or leaking credentials.
- Keep writes disabled until privacy checks work and a specific remote push
  is authorized. Then verify atomic publication and restoration from the
  approved private target. Document any unsupported operation as a blocker.

## 6. Unattended operation and audit

- Add read-only status and integrity checks. Detect stale copies, missing
  refs, damaged objects and insufficient storage. Measure hourly run cost.
- Test systemd units locally and simulate overlap, reboot, missed runs and
  webhook failure. Check redaction and deduplication with a fake receiver.
- Before deployment, rehearse independent recovery and document retention,
  credential renewal and incident response. Obtain explicit authorization
  separately for real notifications and service deployment.
