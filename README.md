# por-favor

> **sudo, but with trust issues.**
or
> **A tiny gatekeeper standing between users and terrible ideas.**

`por-favor` is a small Go utility for running a very specific set of commands with elevated privileges.

It is somewhere between `sudo`, `gosu`, a command allowlist, and an overly suspicious security guard.

## Features
 * Run directly as `por-favor COMMAND ...`
 * Or symlink it as the command itself
 * Command and argument validation
 * Escalate only approved invocations
 * Run non-approved invocations normally as the current user
 * Resolve privileged binaries only from protected system paths
 * Use a controlled environment for privileged commands
 * Keep service-account credentials hidden from the caller

## How it works

```text
command
   │
   ▼
parse + validate
   │
   ▼
eligible for escalation?
   /        \
 yes         no
  │           │
  ▼           ▼
run as      run normally
service     as caller
account
```

Commands can be invoked explicitly:

```sh
por-favor git clone git@github.com:username/example.git
```

or `por-favor` can masquerade as the command itself through a symlink:

```text
$HOME/.local/bin/git -> /usr/local/libexec/por-favor
```

allowing the exact same operation to look like:

```sh
git clone git@github.com:username/example.git
```

Either way, `por-favor` figures out which command is being requested, parses its arguments, runs command-specific validation, determines whether privilege escalation is required, and executes the real binary from a protected system location with more protection like setting ENVs etc. But if validation says no escalation then also command will run without escalation.

The user's `PATH` does not decide what privileged executable gets launched.

Real binaries are resolved only from protected locations such as:

```text
/bin/
/usr/bin/
/usr/local/bin/
```

So this:

```sh
PATH="$HOME/definitely-not-malware:$PATH"

por-favor git clone ...
```

does not convince privileged `por-favor` to execute:

```text
$HOME/definitely-not-malware/git
```

Neither does:

```sh
git clone ...
```

when `git` is the `por-favor` symlink.

Nice try.

## Why not just sudo?

Because `sudo` intentionally provides a much more general privilege boundary.

That comes with properties that may be undesirable for tightly constrained automation.

**sudo remembers you:**
After successful authentication, `sudo` normally maintains a timestamp credential for a limited period

