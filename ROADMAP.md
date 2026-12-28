# Chromie roadmap

The next milestone is local backup and restore. Review [the design](DESIGN.md)
before starting the engine. Each milestone ends with reproducible tests, native execution
and a short record of limitations. Use synthetic data and disposable local
repositories unless a specific live operation has been authorized.

## 0. Git probe — complete

The pinned compiler checks, lints, tests and builds the package. Running the
binary prints Git's version. A unit test checks arguments and the five-second
budget.

## 1. Blood 0.0.25 feasibility — complete for offline development

**Decision.** Continue with pinned Blood and native Git. Proceed to the
offline planner using the [version 1 schema](DESIGN.md#version-1-configuration).
Keep provider access disabled. Recheck these probes before toolchain upgrades.

| Area | Linux result | Evidence and limits |
| --- | --- | --- |
| Processes | Pass | [Subprocess tests](process_tests.blood) cover literal arguments, isolated environment, nonzero exits, signals, spawn failures and bounded output on both streams. [Git tests](git_tests.blood) send ref transactions through stdin. |
| Timeouts | Pass | Stalled children expire even with closed pipes. A descendant in the same process group releases its lock. Detached processes remain untested. |
| JSON | Pass | [Typed fixtures](config_tests.blood) preserve 64-bit IDs, reject ambiguous configuration and accept extra API metadata. |
| Filesystem | Pass | [Storage tests](storage_tests.blood) distinguish rename and directory sync failures, contend across processes and recover after killing a staged writer. Power loss and the deployment mount remain untested. |
| HTTP | Pass on loopback | [HTTP tests](http_tests.blood) exercise synthetic credentials on stdin, pagination, 401, 403, 429, 5xx, timeouts, disconnects, response limits and cross-origin isolation. The fixture handles one next link. |
| Errors | Pass | An offline source leaves its old refs intact. The next fetch succeeds and the test batch returns 2, then 0 on clean retry. Native probe failures return 1. Neither captured stream exposed planted markers. |
| Testing | Pass | Blood service layers inject failures. Native tests use disposable files, Git repositories and local sockets. A restore after garbage collection matched every ref and sample file and passed `git fsck --full`. |

**HTTPS recommendation.** Evaluate system curl as the production API
client while the [Blood TLS warning](https://github.com/anomalyco/blood#readme)
applies. In a separate manual check, curl 8.24.0 connected to a temporary
OpenSSL server over a private Unix socket. It rejected an untrusted
certificate and a trusted certificate for the wrong hostname (both exit 60).
It returned HTTP 200 for the matching hostname with explicit trust.
This tested [curl certificate checks](https://curl.se/docs/sslcerts.html)
in isolation. The Blood client, homelab trust store and real providers
still need verification before live use.

## 2. Offline inventory and planning — complete

The [planner tests](plan_tests.blood) cover paginated fixtures, exclusions,
private repositories, forks, archives, identity changes and incomplete input.
The CLI emits a deterministic redacted plan without touching backup storage.
Two overlapping native invocations with the same config and 6,000 synthetic
records produced one lock winner. This lock covers that configuration inode
only. Use a stable storage lock before introducing backup writes.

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
