# Working on Chromie

Read README.md, DESIGN.md, ROADMAP.md and the relevant source before editing.
Local capture, replication and recovery are implemented. Keep live provider
validation separate from offline development. Work one milestone at a time.

## Workflow

- Work directly on local `main` unless asked otherwise. Preserve unrelated
  edits. Make small, logically scoped Conventional Commits.
- Use Blood and native Git. Respect the toolchain pin in `package.blood`.
  Keep code and documentation simple. Explain new Blood features and tradeoffs.
- Run `blood guide`, `blood guide list` and `blood guide std`. Check topic
  guides, `blood show <symbol>` for installed source and the
  [official docs](https://github.com/anomalyco/blood). Verify syntax and APIs.
  Reproduce limitations before proposing a workaround, dependency or language.
- After edits run `blood check`, `blood lint` and `blood test`. Check and test
  auto-sync disk. Build with `blood build chromie.main -o ./chromie` and verify
  executable behavior in isolation. Report any checks that could not run.

## Safety

- Use only disposable local Git repositories, synthetic fixtures and loopback
  services in tests. Isolate HOME, Git config, credential helpers and hooks.
  Never use personal clones or credentials as fixtures.
- Never publish private code. Require explicit authorization for real pushes,
  external repository creation, live notifications or service deployment.
  Do not change global Git configuration. Keep real provider checks separate
  from automated tests.
- Keep credentials, OAuth state, webhook URLs, private mappings, backups and
  sensitive config outside the checkout. Never commit them. Use least privilege.
  Log allowlisted fields only. Never print authenticated URLs, raw child
  output from backup operations, request headers or sensitive errors.
- Use bounded, noninteractive commands with explicit arguments. Treat remote
  names, refs and responses as untrusted. Require explicit private destination
  mappings. Never guess a target or create one automatically.
- Preserve verified restore points. Never mirror-push, force updates, move tags,
  propagate deletions or prune backup history. Stop on divergence and report
  it for review. Test failure, retry, integrity and restoration before trusting
  a new write path.
