# Sprint 6 testing and verification

See the [Sprint 6 report](../Sprint_Report/Sprint6_Report.md) for the full testing summary and [demo video](../Video/Sprint6_Demo.md) for real-device footage.

## Automated checks

| Change | Result reported during Sprint 6 |
|---|---|
| Android and Wear OS possession rules (PR #43) | 132 unit tests, 14 phone emulator UI tests, and 9 Wear OS emulator UI tests passed |
| iPhone and Apple Watch possession rules (PR #42) | 66 iOS unit tests passed |
| Apple Watch workout session (PR #45) | 91 iOS unit tests passed; signed device build succeeded |
| Repeated-shot counting (PR #46) | 98 iOS unit tests passed; signed device build succeeded |
| Bonjour advertising fix (#31) | 108 iOS unit tests passed on the fix branch; signed build contained both Bonjour service entries |

Counts are from different revisions and should not be added together. This is a summary of recorded results, not a fresh test run or a raw log archive.

## Physical-device and user testing

The team reported successful real-device checks for possession restrictions, Apple Watch launch and scoreboard behavior during a 1v1 match, repeated-shot counting, and nearby connections. The team also verified player identity and live match controls on the separate #48 test branch. User testing took place, and the final client demo showed the app running on real devices.

## Limitations

- Separate automated watchOS tests were not run in the reported checks; a watch simulator build is not a test run.
- The Bonjour fix was merged. The nearby store-test follow-up in #31 remained open.
- #48 was tested on its branch; that does not mean it was merged.
- The codebase was handed off. TestFlight and Google Play internal distribution were not confirmed.
