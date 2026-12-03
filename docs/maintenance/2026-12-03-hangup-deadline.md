# Hangup confirmation deadline

## Incident evidence

The user saw `正在核对通话状态…` for minutes and clicked hangup twice; they did not unplug the module. The local kernel log recorded 65 disconnect events on USB location 02124400 from 14:44:39 to 14:46:38 (+08). A later process sample at 14:47:54 showed normal SMS polling, and the UI showed completed history entries. No adb process was running at inspection time. These observations do not establish what triggered the USB disconnects or the precise earlier call-state sequence.

## Reproduced software defects

`CallRecoveryDeadline` reset on `.ending`. A second hangup during `.recovering` therefore restarted the 30-second wait. `terminateAndConfirmCall` also applied an active CLCC response while trying to hang up, resetting the timer again, and ran up to four query/retry rounds without checking a shared deadline.

Hangup and recovery now share one monotonic deadline. A still-present call during termination stays in `.ending`; it is not reported as resumed. No further query or ATH retry starts once the budget is exhausted. The final state remains `.recovering` with `recoveryTimedOut`, preserving the distinction between unknown state and confirmed hangup. An already-running USB operation must still return before the serial queue can publish the timeout; this patch does not impose a hard wall-clock deadline on OS driver calls.

## Validation

- Added a repeated-click/ending-phase regression to `CallRecoverySelfTests` (failed before the fix).
- Added `CallHangupDeadlineSelfTests`, executing the production termination method against virtual-time USB boundaries. Slow CLCC/ATH responses stop additional rounds; still-active responses cannot clear the deadline; a confirmed empty CLCC still ends normally (failed before the fix).
- Real-device reproduction after installation remains necessary. This patch does not claim to fix the underlying USB disconnect storm.
