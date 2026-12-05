# Sprint 6 Report (November 1–December 4, 2026)

- **Team 11:** Kellam Adams, Melvin Sanare, Kaleb Kebede
- **Project:** Squatch Sports Basketball Training App – Android/Wear OS Expansion and Gamification
- **Client:** Squatch Sports (Mike Niehl, Preston David)

## Sprint 6 Demo Video

[Watch the Sprint 6 demo on YouTube](https://youtu.be/rrwoGqF9EaE)

## What's New (User Facing)

- **1v1 possession rules:** On iPhone, Apple Watch, Android, and Wear OS, players can’t score out of turn. In a nearby match, each player controls only their own side. A single phone can still keep score for both sides when there’s no second phone.
- **Apple Watch during 1v1:** Starting a match on the iPhone can open the companion app on a paired watch. With HealthKit permission, a workout session keeps the scoreboard available during play without saving a workout to Apple Health.
- **More reliable watch training:** Repeated makes or misses from the iPhone count separately on Apple Watch. The sprint also improved watch swipe handling and recovery when the watch misses the start of a workout.
- **Nearby discovery on iPhone:** The app now declares both Bonjour service types needed for nearby play, addressing the “Advertising failed” issue seen on physical iPhones.
- **Tested separately:** Kaleb’s final-demo branch fixes both phones showing “You” and adds clearer **Undo**, **Restart**, and **End** controls. These changes were tested on devices but were not merged into `main`.

## Work Summary (Developer Facing)

Sprint 6 focused on bug fixes, physical-device validation, and handoff. The team applied possession rules to both mobile platforms and their watch companions. On Apple Watch, a HealthKit workout session supports the live 1v1 scoreboard, and the team configured provisioning for both Apple targets. Workout shot messages now carry unique IDs so consecutive identical shots count separately while duplicate deliveries are ignored. Real-device testing also uncovered watch gesture and workout-start issues, and a missing UDP Bonjour declaration for nearby iPhone discovery.

## Completed Issues and Changes

- [#25 — Restrict 1v1 controls based on player and possession](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/25): merged in [PR #42](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/pull/42) and [PR #43](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/pull/43).
- [#36 — Keep the Apple Watch app on screen during 1v1](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/36): merged in [PR #45](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/pull/45).
- [#19 — Count repeated identical shots on Apple Watch](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/19): merged in [PR #46](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/pull/46).
- [PR #47 — Fix watch swipes and missed workout starts on real devices](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/pull/47): merged.

## Unfinished Work

- [#31 — Nearby 1v1 follow-ups](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/31): the Bonjour fix was merged; converting the four nearby store tests so the runner discovers them remains open.
- [#48 — Nearby player identity and live match controls](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/48): implemented and device-tested on [`kaleb-final-demo-fixes`](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/tree/kaleb-final-demo-fixes), not merged into `main`.
- [#34 — Deployment and distribution](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/issues/34): the team installed development builds on real devices and handed off the codebase. TestFlight and Google Play internal distribution were not confirmed.

## Team Contributions

Story points are retrospective estimates of task size, not hours or estimates recorded during sprint planning. The shared #25 work is split by platform and counted once overall.

| Team member | Sprint 6 work | Estimated story points |
|---|---|---:|
| Kellam Adams | Android/Wear OS possession rules (#25), Apple Watch HealthKit session (#36), repeated-shot fix (#19) | 10 |
| Melvin Sanare | Watch swipe and workout-start fixes (PR #47), Bonjour advertising fix (part of #31) | 4 |
| Kaleb Kebede | iPhone/Apple Watch possession rules (#25), nearby identity and live controls (#48) | 5 |
| **Total** | **16 merged; 3 device-tested on the #48 branch** | **19** |

## Testing and Validation

### Automated checks

| Check | Result |
|---|---|
| Android/Wear OS possession-rule change | 132 unit tests passed; 14 phone and 9 Wear OS emulator UI tests passed |
| iOS possession-rule change | 66 unit tests passed, including 7 new tests |
| HealthKit workout session | 91 iOS unit tests passed, including 25 new tests; signed device build passed after provisioning |
| Repeated-shot fix | 98 iOS unit tests passed, including 7 new tests; iPhone and watch simulator builds and signed device build passed |
| Bonjour fix branch | 108 iOS unit tests passed; signed build confirmed both TCP and UDP services in the app’s Info.plist |

These counts come from different revisions and are not additive. Building for the watch simulator is not the same as running watch tests.

### Real-device and user testing

The team reported that real-device testing confirmed the possession restrictions, Apple Watch launch and scoreboard behavior during a match, repeated-shot counting, nearby connections, and the player identity and live controls on Kaleb’s test branch. User testing took place, and the clients saw the full app running on real devices at the final demo.

### Usability and reliability

Mouse clicks in the simulator were more precise than finger taps on small screens. Testing on hardware exposed controls that needed adjustment. Physical-device testing also surfaced local-network and watch behavior that successful simulator builds alone did not verify.

## Screenshots

- **iPhone:** [Dashboard](../Report_Screenshots/ios_dashboard.png) · [Dashboard detail](../Report_Screenshots/ios_dashboard_2.png) · [1v1 home](../Report_Screenshots/ios_1v1_home.png) · [Live match](../Report_Screenshots/ios_1v1_match.png) · [Nearby players](../Report_Screenshots/ios_nearby.png)
- **Apple Watch:** [1v1 scoreboard](../Report_Screenshots/watch_1v1.png) · [Workout](../Report_Screenshots/watch_workout.png)
- **Android and Wear OS:** [Android dashboard](../Report_Screenshots/android_dashboard.png) · [Wear OS workout](../Report_Screenshots/wear_workout.png)

## Code Files for Review

- [MatchWorkoutSessionManager.swift](../../../Squatch%20Sports%20Basketball%20Training%20WatchOS%20Companion/MatchWorkoutSessionManager.swift) — workout session lifecycle.
- [SharedWorkout.swift](../../../Squatch%20Sports%20Basketball%20Training%20WatchOS%20Companion/SharedWorkout.swift) — iPhone/watch messaging and shot deduplication.
- [MatchView.swift](../../../Squatch%20Sports%20Basketball%20Training%20WatchOS%20Companion/OneOnOne/MatchView.swift) — iPhone possession controls; see the [#48 commit](https://github.com/KellamA/Squatch-Sports-Team-11-Capstone-Project/commit/5deec86) for the separate live controls changes.
- [MatchRules.kt](../../../android/shared/src/main/java/com/squatchsports/training/shared/MatchRules.kt) — Android/Wear OS possession rules.
- [iPhone Info.plist](../../../Squatch%20Sports%20Basketball%20Training%20WatchOS%20Companion/Info.plist) — Bonjour service declarations.

## Client Meetings and Handoff

- **November 11, 2026 — Sprint 6 planning:** The team discussed Sprint 6 objectives with the clients and agreed to focus on a few bug fixes.
- **December 4, 2026 — Final demo and handoff:** The team demonstrated the full app to the clients on real devices and handed off the codebase to Squatch Sports.

## Responsible Use of Generative AI

The team used AI-assisted coding tools to help implement fixes, add regression tests, and review build results. Automated checks helped catch regressions, but they did not replace physical-device testing, especially for nearby play, watch behavior, and touch input. The team remained responsible for reviewing changes, testing them on hardware, and deciding what to merge and hand off.

## Retrospective Summary

The project was a success. After troubleshooting, the team verified that the app worked on real devices and demonstrated it to the clients. The biggest surprise was the gap between simulator and hardware testing: a mouse click is more precise than a finger tap on a small screen, so some controls that worked in the simulator needed adjustments on real devices.

If we did the project again, we would test on physical phones and watches from the first sprint instead of waiting until the final sprint. That would give us more time to catch and fix problems that only show up on hardware.
