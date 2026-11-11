# Recover calls after USB re-enumeration

## Evidence

On 2026-11-11 (Asia/Singapore), an incoming call was automatically answered at
12:39:41 and produced approximately four seconds of recording. At 12:39:46.568,
the kernel reported `Baiwang@02124400` hardware connection lost. At 12:39:47.054
it enumerated the module again with a new USB instance. The recovery UI timed
out; the user confirmed that pressing reconnect restored service. No external
ADB server was running when inspected.

USB idle-read timeouts alone are not evidence of the fault. The decisive evidence
is the hardware-loss/re-enumeration sequence. The physical cause of that loss
(device, hub, cable, power, firmware, or host) is not established.

## Defect and repair

The recovery loop reopened the same port but rejected its changed registry ID,
then retried until the deadline. Rejecting old-session operations is correct;
retaining the stale local session until manual intervention is unnecessary.

When a nonzero new registry ID is discovered on the pinned port, retire local
ownership only, after local audio has stopped. Record the former call as status
unknown; do not claim successful hangup. Clear old backend ownership and let the
next normal discovery tick query CLCC before initialization. Never send the old
session's ATH or media cleanup commands to the new instance. Refuse automatic
retirement while an action/eSIM operation or unresolved audio cleanup remains.

Queued command-stream callbacks are tagged with the modem generation, preventing
old RING/NO CARRIER events from mutating a newly discovered session.

## Verification

- Added recovery cases first; observed missing-helper compilation failure.
- Production recovery operation passes changed/same/unknown identity, wrong port,
  busy action, eSIM and unresolved audio cleanup tests.
- Production stream callback passes same-generation delivery and stale-generation
  rejection tests using a controllable queue.
- Fresh code review found no blocking issues. The complete hardware-loss sequence
  still needs field validation; unit tests do not replace that validation.
- Final full `scripts/run_tests.sh` completed successfully, including both new
  recovery tests. Signed universal build 121 passed archive verification and was
  installed locally. Native UI confirms module connected and QDC507 voice support.
