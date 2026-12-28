# Chromie

Chromie is a personal Git backup utility in [Blood](https://blood-lang.org/),
named after the Bronze Dragonflight's time traveler. The goal is one hourly
Linux job that reads GitHub, keeps local bare backups and updates explicitly
mapped private Tangled repositories. Development machines can keep pushing
to GitHub as usual.

**Today Chromie only runs `git --version` with a five-second timeout.**
It needs no credentials, contacts no remotes and creates no backups.
Do not rely on it for recovery yet.

The proposed design keeps historical branch and tag snapshots locally.
A force-push, deletion or compromised upstream must leave older restore
points available. See [DESIGN.md](DESIGN.md) for failure and recovery
semantics and [ROADMAP.md](ROADMAP.md) for the next experiments.

## Development

Install Git at `/usr/bin/git`, Clang 16 or newer and the Blood version pinned in
`package.blood` (0.0.25). Check the [platform requirements](https://github.com/anomalyco/blood#readme).
For a new Linux installation, download and review the installer before running it.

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

## Reading the probe

In [main.blood](main.blood), the command builder has no host effects, so
its test can inspect arguments without launching Git. Blood's `needs` lists
the services a function uses. Its `fails` lists the errors it can propagate
with `?`. That distinction will let us substitute test services and handle
one repository's failure without abandoning the rest.

[process.blood](process.blood) uses `std.sys.run_bytes` to bound both output
streams. The probe accepts up to 4096 bytes per stream, decodes successful
stdout as UTF-8 and exits 1 on failure. Child diagnostics never appear in
the error message. Tests use fixed shell fixtures, while the probe runs
Git directly with a minimal environment and no interactive input.

Start with `blood guide`, `blood guide list` and `blood guide std`. Compare
`blood show std.sys.run_bytes std.sys.Command` with the
[official guide](https://github.com/anomalyco/blood/tree/dev/docs/guide).
Use the installed source for release-specific behavior. Follow
[AGENTS.md](AGENTS.md) and keep all integration tests local and disposable.
