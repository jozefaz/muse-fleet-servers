# Operating principles

This fleet operates by these rules. The author learned each rule from
a real incident. This document states the principle without the
narrative, because the principle is the part that transfers.

## Record first

A run that makes or replaces a credential writes the value to the
credential vault first. The same rule applies to any value that the
operator cannot derive again. The run reads the value back from the
vault. The run does these steps **before** the change and before any
check step.

These steps apply also if the value is still unconfirmed. Never
change-then-record. A failed or aborted run must always leave the
value recoverable.

## Verify, do not wait

In any automation or multi-step run, poll for the actual completion
condition. Examples are a state, a port that answers, a service that
responds, and a completed checksum. Continue at the moment that the
condition is true. Never use fixed sleeps or hard timeouts as the
mechanism for a run.

An overall cap may exist, but only as a last-resort abort guard. If a
run reaches the cap, that event is a failure. Report the failure. A
timeout or an unknown state on a destructive step means **stop**. It
does not mean "proceed carefully."

## Read back the armed state before destructive steps

Before a reboot, shutdown, boot-order change, or installer-adjacent
step, read back the state that makes the step dangerous. That state is
the netboot registry entry, the boot order, and the health of the HA
peer. A safeguard *described* is not a safeguard *enforced*. Make sure
that the guard is in the state that you believe it is in. Do the
read-back in the same run, immediately before the step. A logged
anomaly stays open until the operator examines its dependents.

(The expensive version of this lesson: a finished server entered its
unattended installer again. Its registry entry still said `install`.
Nobody read the entry back before the first network-first reboot. The
data pool survived. The OS did not.)

## Know what success looks like on the wire

An HTTP 404 from a first-boot phone-home can be the success signature.
This is true if the job of the beacon is to put a line in a log. Judge
the phone-home by the log line, not by the status code. Before you
use a signal for automation, find the true meaning of the signal.

## Diff the whole pattern

Compare a finished machine with the **full** configuration pattern of
a reference machine. Do not compare only the settings that you
intended to change. A partial check can pass while the one attribute
that you did not diff differs quietly.

## Vendor docs before clever workarounds

When the behavior of a system contradicts your model of the system,
examine the vendor documentation for the exact version. Examine the
documentation before you build a workaround. Base new configuration
on a named example that works. Do not compose new configuration
without an example.

## Fail loud, not half-up

A service that loses one of its legs must exit where the operator can
see it. The service must not continue in a state that looks healthy.
Supervisors enforce invariants at startup. A supervisor stops the full
unit when any leg fails.

## Leave sessions clean

Log out of device sessions explicitly. Sessions that end by timeout or
by a dropped connection accumulate. On some platforms, the sessions
eventually fill the session table. The full table then locks the
operator out of the device that the operator tried to fix.
