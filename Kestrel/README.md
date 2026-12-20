# Kestrel (working name)

A calm, local-first personal task manager for iPhone and iPad, built from the Project Kestrel plan.

## Open it

Needs a Mac with Xcode 16 or newer (iOS 17+ target) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
cd Kestrel
xcodegen generate
open Kestrel.xcodeproj
```

Set your team under Signing & Capabilities, and change `com.example.kestrel` in `project.yml` to your own bundle ID.

Run the logic tests without the app:

```sh
cd Packages/KestrelCore && swift test
```

## Layout

| Path | What |
| --- | --- |
| `Packages/KestrelCore` | Pure Swift, no UI: quick-add parser, suggestion engine, capacity math, recurrence, export. Has unit tests. |
| `Kestrel/Models` | SwiftData models (`TaskItem`, `Area`, `Project`), which tasks belong in each view, and the complete/plan actions |
| `Kestrel/Services` | Read-only EventKit calendar, settings, and `Planner`, which links them to the engine |
| `Kestrel/Views` | My Day, Inbox, Upcoming, Someday, Areas & Projects, Quick Add, Task detail, Focus, Settings |

## What works (v0.1)

- **Quick Add** (+ button, or ⌘K on a hardware keyboard): parses `~45m`, `#tags`, `tomorrow 3pm`, `next tue`, `dec 4`, `every 1st`, `every weekday 9:15am`, `due fri`, and `someday`. With no date typed, it offers three ranked time chips (next open gap, first opening the next day, lightest day this week) plus Inbox. Return takes the top chip.
- **Do On vs Deadline**: a soft plan is separate from a hard deadline. Only deadlines are shown in red.
- **My Day**: capacity bar (planned vs free time), a rollover tray for unfinished plans (Today / Tomorrow / Someday), today's calendar, plan list, done list.
- **Suggestion engine**: finds free calendar gaps, keeps a buffer around meetings, sorts tasks into calls/errands, deep work, or personal by their words and tags, follows your work hours and days, and skips days that are already full.
- **Bump to next free slot**: swipe in My Day, or use the button in task detail.
- **Focus mode**: optional and off by default. A single-task timer that logs the time spent, then offers a break.
- **Repeating tasks**: completing one creates the next occurrence.
- **Export**: JSON and Markdown from Settings.

## Not built yet

- Morning triage prompt and evening shutdown summary
- Habit tracker and Eisenhower matrix (the plan's other optional tools)
- Sync between devices (the plan suggests a CRDT or a sync engine like ElectricSQL or PowerSync). For now, data lives only on the device.
- Mac, Windows, Android and web clients
- Widgets, notifications, app icon
- Reordering tasks by drag, search, custom filters
