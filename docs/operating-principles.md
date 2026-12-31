# Operating principles

The rules this fleet is run by. Each one was learned from a real
incident; the principle is stated without the narrative, because the
principle is the part that transfers.

## Record first

Any run that generates or replaces a credential — or any value that
cannot be re-derived — writes the value to the credential vault and
reads it back **before** the change is applied and before any
verification step, even if the value is still unconfirmed. Never
change-then-record. A failed or aborted run must always leave the
value recoverable.

## Verify, don't wait

In any automation or multi-step run, poll for the actual completion
condition — state, port answering, service responding, checksum done —
and proceed the moment it verifies. Never pace steps with fixed
sleeps or hard timeouts as the mechanism. A generous overall cap may
exist only as a last-resort abort guard, and hitting it is a failure
to report, not a normal path. A timeout or an unknown state on a
destructive step means **stop**, not "proceed carefully."

## Read back the armed state before destructive steps

Before any reboot, shutdown, boot-order change, or installer-adjacent
step, read back the state that makes the step dangerous: the netboot
registry entry, the boot order, the HA peer's health. A safeguard
*described* is not a safeguard *enforced* — check that the guard is
actually in the state you believe it is, in the same run, immediately
before the step. A logged anomaly stays open until its dependents are
checked.

(The expensive version of this lesson: a finished server was sent
back into its unattended installer because its registry entry still
said `install` and nobody read it back before its first
network-first reboot. The data pool survived; the OS didn't.)

## Know what success looks like on the wire

A first-boot phone-home that returns HTTP 404 can be the success
signature — if the beacon's job is to land in a log, judge it by the
log line, not the status code. Before automating against any signal,
establish what the signal actually means.

## Diff the whole pattern

Verify a finished machine against a reference machine's **full**
configuration pattern, not just the settings you intended to change.
Partial checks pass while the one attribute you didn't diff quietly
differs.

## Vendor docs before clever workarounds

When behavior contradicts your model of a system, check the vendor's
documentation for the exact version before building a workaround.
Model new configuration on a named, working example rather than
composing it from scratch.

## Fail loud, not half-up

A service that has lost one of its legs should exit where the operator
can see it, not limp on in a state that looks healthy. Supervisors
enforce invariants at startup and tear the whole unit down on any
leg's failure.

## Leave sessions clean

Log out of device sessions explicitly. Sessions left to die by
timeout or dropped connections accumulate — on some platforms they
eventually fill the session table and lock you out of the box you
were trying to fix.
