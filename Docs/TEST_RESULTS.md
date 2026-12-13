# Test results

## Cloud Mac (GitHub Actions) — 2026-12-13 (build 40: Floor Ready redesign)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 354 / 354 (adds a Settings search test for "graphite", "concrete", "match iphone") |
| **SecondBrainTests** (SwiftData integration) | ✅ run 49072815091 |
| **SecondBrainUITests** | ✅ 50 / 50: 47 in run 49072815091; the other 3 (two Planner tests and the Undo test) tapped under the new bottom action bar and pass after scrolling clear of it (run 49077635624, using the new `ui_only` input) |
| Signed release + TestFlight upload | ✅ **Build 40** (run 49077543438) |
| On-device checks still to do | Both themes on a real phone; tap a photo in a note (viewer now opens full screen); Planner action bar at large text sizes |

## Cloud Mac (GitHub Actions) — 2026-12-12 (build 39: names misread in schedule screenshots)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 353 / 353, adding ScreenshotNameRepairTests: a middle initial read as "8" ("Dana 8 Whitfield") and a digit inside a word ("J0nes") are put back; dates, times, "Aisle 5" and job titles are left alone; roster import repairs the same way |
| **SecondBrainTests** (SwiftData integration) | ✅ run 49014053678 |
| **SecondBrainUITests** | 49 / 50 (run 49014053678). testCompletingATaskCanBeUndone didn't see the Undo toast after a swipe in this afternoon run, on all four tries; it passed in build 38's run and nothing it touches changed, so it looks time-of-day dependent. To look into |
| Signed release + TestFlight upload | ✅ **Build 39** (run 49015376552) |
| On-device checks still to do | Re-import the schedule screenshot whose first person went missing |

## Cloud Mac (GitHub Actions) — 2026-12-12 (builds 37 and 38: left early, coverage goals, your own start-of-shift steps, Settings search, setup files)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 350 / 350 (was 316): left early and cover, hand-overs (someone else's same-named piece never takes theirs), coverage goals, start-of-shift step lists and suggestions, Settings search index (every entry points at a real row), setup file opening |
| **SecondBrainTests** (SwiftData integration) | ✅ run 48954740155, adding Planner2Tests, Shift2Tests (fixed schedule), Settings2Tests |
| **SecondBrainUITests** | ✅ 50 / 50 on the first try (run 48954740155, Apple silicon), adding left early with cover and Back on the floor, coverage goals in Heads up and the week, Edit steps, Settings search jumping to Appearance and opening screens, and Discard closing Capture. Where the list lands after a search jump is marked as checked on a device |
| Code review | An independent agent reviewed the round: 7 findings, all fixed (left-early pieces lost when someone else had the same piece name; lock window not taking the keyboard and VoiceOver; Back on the floor and Call-off on closed or left-early rows; templates giving work to people who left; Settings search notes; start-of-shift tests depending on the simulator's schedule). The lead also moved App Lock and the app-switcher cover into their own window above sheets |
| Signed release + TestFlight upload | ✅ **Build 37** (run 48950606759) and ✅ **Build 38** (run 48955665269). Build 38 puts Settings search results back in place of the list, because the layered list in 37 could still be reached with VoiceOver while searching |
| On-device checks still to do | Open a setup file from AirDrop and from Files; the start-of-shift widget's tick and the Watch section; App Lock with a sheet open (lock covers it; keyboard doesn't come back); Settings search jump to a far row |

## Cloud Mac (GitHub Actions) — 2026-12-11 (build 36: five-area pass, SwiftUI review fixes, code review fixes)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 316 / 316 (was 241): Who can run what, cover a call-off, quick dates, similar tasks, shout-outs, start your shift, starter packs, note templates, people glance, setup files (including possessive names) and the renamed routine id |
| **SecondBrainTests** (SwiftData integration) | ✅ runs 48798469146 and 48812059896, adding TasksTests, ShiftTests, PeopleTests, PlatformTests and NavigationTests (an outside route waits while a sheet has unsaved work, then opens; Not now drops it) |
| **SecondBrainUITests** | ✅ 44 / 44 (run 48824046850, Apple silicon), including the new Who can run what, cover a call-off, give to several, undo, Select, Capture date chips, shout-out log, starter pack, quick follow-up, share your setup and discard-before-closing tests. The standards reading test failed once and passed on its retry. Along the way: Plan the day, Check in and Timeline moved out of More (test updated), iOS 26 shows confirmation questions as popovers without a cancel button (tests check the action instead), and one run never started because GitHub had no Mac runner free |
| Code review | An independent agent reviewed the five agents' commit: 17 findings (8 bugs, 5 rule issues, 4 test issues). Fixed: Can run wiping marks, template notes deleted on a tab switch, names missed by the setup file, safety items moved from reminders/Watch/Shortcuts/VoiceOver, shout-out swipe, overnight start-of-shift card, follow-up dates, quick follow-ups logged as talks, history source, Watch empty submits, company terms in a routine id and sample task, and the four fragile tests. Wording changed instead: day templates in a setup keep each job's assignment without names |
| Signed release + TestFlight upload | ✅ **Build 36 uploaded** (run 48812082492) |
| On-device checks still to do | Widget complete and next-shift toggles (custom toggle style in a widget); a notification or widget opened while Quick Capture has text (banner, then opens on close); VoiceOver actions on task rows; Home's main button near the end of a shift; a setup file sent to another phone |

## Cloud Mac (GitHub Actions) — 2026-12-08 (build 35: No date? Due today in Capture)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 241 / 241 (no engine changes) |
| **SecondBrainTests** (SwiftData integration) | ✅ run 48132160426, adding: a date cleared in Adjust stays cleared, and the setting off or on decides whether an undated capture is due today |
| **SecondBrainUITests** | ✅ 34 / 34 on the first try (run 48132160426, Apple silicon), adding: Capture shows **No date? Due today** when there's no date, saving with it on puts the item on Tasks › Today, and the next capture shows it still on. UI tests now start with the setting off |
| Signed release + TestFlight upload | ✅ **Build 35 uploaded** (run 48142102531) |
| On-device checks still to do | Capture something with no date with the switch on and see it on Today; check Siri capture follows the setting |

## Cloud Mac (GitHub Actions) — 2026-12-05 (build 34: stop repeating, Home notes, due today for imports)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 241 / 241 (no engine changes) |
| **SecondBrainTests** (SwiftData integration) | ✅ run 47548043109, adding: Stop repeating removes upcoming un-started copies even when edited, keeps today's, started ones and history, and nothing new is made after; stopping from a future copy keeps that copy; Due today gives undated imported items today (all day) and keeps stated dates, notes and repeating items as they are |
| **SecondBrainUITests** | ✅ 33 / 33 (run 47548043109, Apple silicon), adding: Stop repeating from a repeating task's screen (asks first, then Repeats shows Stopped), and Due today if no date on the import review (Today chip, then on Tasks › Today). The Plan the day test failed once and passed on its retry. The first run (47545129924) passed the stop test; the import test looked for "Today" while the chip reads "Today 5", which the test now allows for |
| Screenshots | run 47551913647 (started with the upload) |
| Signed release + TestFlight upload | ✅ **Build 34 uploaded** (run 47551911185) |
| On-device checks still to do | Stop a repeating task from its screen and from a long-press on Home; check the rest of the week's copies are gone; unpin and delete a pinned note from Home; import notes with Due today on |

## Cloud Mac (GitHub Actions) — 2026-12-05 (build 33: check-in, Plan the day, timeline, templates, Siri)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 241 / 241, adding 6: checking in marks pieces done or behind (ignoring pieces not assigned; close-out starts from it and clears behind), Plan the day (last time, starred key tasks nobody has, then the job's least-used key tasks; nobody with an assignment or called off is touched), the coverage timeline (rounded span, lunches off the floor, thinnest hour), day templates by job (last time's match first, blocks only replace when asked), Siri answers (who's on a task or an area now, names and first names, two people with one first name, called-off left out, what's going on now or next), and older plans still open |
| **SecondBrainTests** (SwiftData integration) | ✅ run 47468943665, adding the check-in reminder (your time, not when past, checked in within the hour or closed out; 6:00 PM until picked) and templates saved and cleared |
| **SecondBrainUITests** | ✅ 31 / 31 on the first try (run 47468943665, Apple silicon), adding: a check-in marking one piece done and one behind, Heads up and the row showing it; adding someone with a job and Plan the day suggesting Zone because it's starred and nobody has it, the coverage timeline, and saving then finding a template |
| Signed release + TestFlight upload | ✅ **Build 33 uploaded** (run 47475430532). Build 32's run (47470447029) stalled in Apple's upload step until its 60-minute limit |
| On-device checks still to do | "Hey Siri, what's going on in Coach Spark", "who's on Zone in Coach Spark", "give Tasha a task in Coach Spark"; a check-in from the Watch; the check-in reminder at your time; apply a saved template on another day |

## Cloud Mac (GitHub Actions) — 2026-12-04 (build 31: heads up, suggestions, copy, week, all teams, widget, reminder, PDF)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 235 / 235, adding 6: usual pieces and the last assignment per person (called-off and later days left out, other teams left out), copying a day (people, assignments to anyone without one, blocks with areas by name), coverage warnings (every-day key task only for jobs working, covered by an area too, nothing to do, more than half at lunch, carried work, empty days quiet), the week with short days, Planner now blocks (no blocks, lunches, past midnight), key-task lists saved before every-day tasks |
| **SecondBrainTests** (SwiftData integration) | ✅ run 47365693292, adding the close-out reminder (before your shift ends or the plan's last shift, not when closed out, too late or nothing assigned), Lock Screen and Watch blocks including last night's overnight block, and the printable PDF (readable text, more pages when long) |
| **SecondBrainUITests** | ✅ 29 / 29 (run 47389066943, Apple silicon), adding: heads up on the sample day, "Same as yesterday" and usual pieces clearing a warning; the week view, all teams today and the PDF share option. The first run (47365693292) got stuck when the simulator stopped answering; the second (47381166620) passed 28 with the close-out test needing to scroll past the new Heads up on the next day, which the test now does |
| Screenshots | ✅ run 47369706839: the Planner with Heads up on the sample day |
| Signed release + TestFlight upload | ✅ **Build 31 uploaded** (run 47369701047) |
| On-device checks still to do | Add the Planner now widget to the Lock Screen and watch it change at a block boundary; check the Watch; get the close-out reminder 30 minutes before shift end; share and print a PDF; star an every-day key task |

## Cloud Mac (GitHub Actions) — 2026-12-04 (build 30: screenshots by date, close-out, huddle)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 229 / 229, adding 7: closing out marks what got done (pieces outside the assignment ignored, reopening keeps marks), unfinished work carries once to the next day and is given out or taken off only when asked, changing a close-out carries nothing twice and takes back work now done, older plans still open, the huddle's team section (call-offs as a count), the day read off a screenshot's heading (not the day buttons; ambiguous, mismatched or far-off dates left for you to pick), and screenshots filed by day (an undated one goes with the one before it) |
| **SecondBrainTests** (SwiftData integration) | ✅ run 47289798336, with the drawn Schedule screen now carrying day buttons and a "Wednesday, Dec 2" heading, read by Vision to the right day |
| **SecondBrainUITests** | ✅ 27 / 27 on the first try (run 47289798336, Apple silicon), adding: close out the sample CAP 2 day, see All done and Not finished on the rows, find the unfinished work on the next day and take it off; the huddle shows who's on what from the Planner and not who called off |
| Signed release + TestFlight upload | ✅ **Build 30 uploaded** (run 47291852415) |
| On-device checks still to do | Pick several real schedule screenshots at once (Today and Tomorrow, plus a scrolled-down one) and check each lands on the right day; close out a real day; open the huddle |

## Cloud Mac (GitHub Actions) — 2026-12-04 (build 29: teams by role, Associates import from any area)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 222 / 222, adding 6: Planner teams follow the role (no role, stocking, GM, Fresh with Stocking, store manager, unmatched), built-in teams and plans saved under the old fixed teams, times without AM/PM by team hours (days, evenings, overnight, varies), areas from job titles, everyone on a screenshot with their titles (absent and not scheduled included, made-up names), and an area from the title or the team when adding to Associates |
| **SecondBrainTests** (SwiftData integration) | ✅ run 47263344057, adding Planner teams following the role until you change them (and reset), screenshot people added to Associates with their area and role group, and the drawn Schedule screen read into everyone for Associates |
| **SecondBrainUITests** | ✅ 26 / 26 on the first try (run 47263344057, Apple silicon), adding: a GM coach plans GM teams and adds one; People grouped by area |
| Screenshots | ✅ run 47265664953: 25-team-planner (stocking coach, unchanged) and 26-planner-gm-coach (GM departments as a row of buttons) |
| Signed release + TestFlight upload | ✅ **Build 29 uploaded** (run 47265661554) |
| On-device checks still to do | Pick GM coach (or your real role) in Settings and check the Planner's teams; Edit teams; import another area's roster in Associates and check titles, areas and role groups |

## Cloud Mac (GitHub Actions) — 2026-12-03 (build 28: Add to Associates from the Planner)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 216 / 216 |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46996440980, with the import summary ("1 new in Associates · 1 already there") |
| **SecondBrainUITests** | ✅ 24 / 24 on the first try (run 46996440980, Apple silicon), adding: More › Add to Associates on the sample CAP 2 day, then the new person in Associates › People with their job as the role |
| Signed release + TestFlight upload | ✅ **Build 28 uploaded** (run 46998258257) |
| On-device checks still to do | More › Add to Associates on a real day; check Associates › People |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 27: absent rows and jobs beside the time)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 216 / 216, adding the Schedule screen as Vision can read it (made-up names): someone Absent at the top isn't given the next person's time and no one is missed, a time read on the job title's line or after it keeps the job, Not scheduled people are left out |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46979344569, with the drawn Schedule screen now starting with an absent person and one time drawn level with the job title, read by Vision into the right names, times and jobs (Stocking 1 TA and TL) |
| **SecondBrainUITests** | ✅ 23 / 23 (run 46979344569, Apple silicon). The capture disciplinary-detail test, unchanged, timed out once waiting on the simulator and passed on its automatic retry |
| Signed release + TestFlight upload | ✅ **Build 27 uploaded** (run 46982640205) |
| On-device checks still to do | Import the same Schedule screenshot again: the person after an absent one is added, every working row has its job, and the absent person isn't added |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 26: import jobs and Associates)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 215 / 215, adding imported people for the Associates list: new names once each with their job as the role, an empty role filled and one you set kept, capitals and a middle initial not making a second person |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46966261633, adding an import that adds a new name to Associates, matches "Avery J Stone" to Avery Stone, and adds no one the second time |
| **SecondBrainUITests** | ✅ 23 / 23 on the first try (run 46966261633, Apple silicon) |
| Signed release + TestFlight upload | ✅ **Build 26 uploaded** (run 46970169171) |
| On-device checks still to do | Import a Roster or Schedule screenshot with "Also add new names to Associates" on; check the jobs and the new Associates |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 25: key tasks by job)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 214 / 214, adding 4: job titles go with the right person on the Schedule and Roster layouts, your own jobs are recognized (a code in brackets dropped), key tasks by job (matching, no repeats, adding jobs, jobs to start with, backup merge), and an import fills an empty job but keeps yours |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46943912799, adding key tasks in backups (merged by job) and removed by Delete all data, and the drawn Schedule screen now read into jobs as well as names and times |
| **SecondBrainUITests** | ✅ 23 / 23 on the first try (run 46943912799, Apple silicon), adding: add a job and a key task, see a person's job's key tasks only, change their job and tap the new job's key task |
| Signed release + TestFlight upload | ✅ **Build 25 uploaded** (run 46946687942) |
| On-device checks still to do | Add your jobs and key tasks; give people jobs; import a Roster or Schedule screenshot and check the job titles |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 24: assignments for the day and call-offs)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 210 / 210, adding 5: an assignment covers work blocks without an area (not huddles), pieces toggle and suggest (most used first, capitals tidied), called-off people leave the blocks but keep their areas, imports keep assignments and call-offs, plans saved before this still open |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46927201155 |
| **SecondBrainUITests** | ✅ 22 / 22 (run 46932678588, Apple silicon), adding: give a person an assignment from a quick pick, then mark them called off. The first run (46927201155) missed the Called off switch below the visible part of the sheet; it now sits higher in the editor. The ambiguous-capture test, unchanged, passed on its automatic retry |
| Screenshots | ✅ run 46930190203: 25-team-planner shows assignments and a called-off person |
| Signed release + TestFlight upload | ✅ **Build 24 uploaded** (run 46930168582) |
| On-device checks still to do | Give someone an assignment with the quick picks; swipe right to mark a call-off and back; share a day |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 23: Planner reads the Roster and Schedule screens)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 205 / 205, adding 4 for screenshots laid out like the Roster and Schedule screens (made-up names): status dots, avatar initials, job titles and buttons skipped, Stock 1 times without AM/PM read as daytime, a time column between the name and the job title |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46916081628, adding a drawn Schedule screen with green status dots read by Vision into names and times |
| **SecondBrainUITests** | ✅ 22 / 22 on the first try (run 46921733360, Apple silicon) |
| Signed release + TestFlight upload | ✅ **Build 23 uploaded** (run 46919058418) |
| On-device checks still to do | Import the same Roster and Schedule screenshots again; check every name and time |

## Cloud Mac (GitHub Actions) — 2026-12-02 (build 22: Planner tab)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 201 / 201, adding 11 for the Planner: overnight shifts with meal lines and screen noise, afternoon times without AM/PM (guessed and marked), other layouts, nothing made up, who's on shift, lunches off the floor, imports by name, copying blocks, sharing |
| **SecondBrainTests** (SwiftData integration) | ✅ run 46837631349, adding plans kept 14 days, in backups, removed by Delete all data, and a drawn schedule read by Vision into names and overnight times |
| **SecondBrainUITests** | ✅ 22 / 22 on the first try (run 46837631349, Apple silicon), adding: open Planner, see the sample CAP 2 day, add a person on Stock 1, add a block and give them an area |
| Screenshots | ✅ run 46838471988, adding 25-team-planner |
| Signed release + TestFlight upload | ✅ **Build 22 uploaded** (run 46842617280) |
| On-device checks still to do | Import a real schedule screenshot; check names, overnight times and AM/PM; share a day |

## Cloud Mac (GitHub Actions) — 2026-12-01 (build 21: camera button in Capture, photos on tasks)

| Suite | Result |
|---|---|
| Compile, SwiftLint, engine, SwiftData integration (including the photo store tests) | ✅ run 46550510762 |
| **SecondBrainUITests** | ✅ 21 / 21 (run 46554999273), including Capture's camera button for a task and the Photos section in an open task and note. The first run's test picked the filter bar instead of a task; it now opens a task by its title. |
| Signed release + TestFlight upload | ✅ **Build 21 uploaded** (run 46557306543) |
| On-device checks still to do | Take a photo from Capture, save as a task, and see it inside the task only; library pick; app switcher cover |

## Cloud Mac (GitHub Actions) — 2026-11-30 (build 20: photos while writing a note)

| Suite | Result |
|---|---|
| **SecondBrainUITests** | ✅ 21 / 21 (run 46528356038, Apple silicon), adding a check that **Add photo** is in Capture for a new note and **Add from library** is in a saved note |
| Signed release + TestFlight upload | ✅ **Build 20 uploaded** (run 46532404140) |

## Cloud Mac (GitHub Actions) — 2026-11-30 (build 18: due today, no matrix; build 19: note photos)

| Suite | Result |
|---|---|
| **SecondBrainCoreTests** (engine) | ✅ 190 / 190, adding `TodayDetectionTests`: 8 urgent phrasings, 8 shift phrasings with their times, shorthand, "before the truck", a safety hazard, and phrases that must not get a date |
| **SecondBrainTests** (SwiftData integration) | ✅ build 18 (run 46442685493). ✅ build 19 (run 46472688420), adding `NotePhotoTests`: photos capped at 2048 px, location removed, order and delete, orphans removed only when old, Delete all data removes photos |
| **SecondBrainUITests** | ✅ 20 / 20 on build 18 (run 46464221584, Apple silicon) and build 19 (run 46479573114), including an ASAP capture that shows "“ASAP” → due today" and lands in Tasks › Today. Two earlier Intel runs were cut off by GitHub partway through the UI tests (no time limit was hit); one also caught a real test bug (the Today chip reads "Today 8"), fixed. |
| Signed release + TestFlight upload | ✅ **Build 18 uploaded** (run 46471003493). ✅ **Build 19 uploaded** (run 46483754031). The run that would have been build 17 sat queued for an Apple-silicon Mac and was cancelled. |
| On-device checks still to do | Note photos from the camera and library, photos covered in the app switcher, no photo in the Notes list or Home, and saving a photo-only note |

## Cloud Mac (GitHub Actions) — 2026-11-27 (build 16, calmer Home)

| Suite | Result |
|---|---|
| Compile, SwiftLint, engine and SwiftData integration tests | ✅ run 45933721418 |
| **SecondBrainUITests** | ✅ 20 / 20, including the new Home checks (counts in the header, one Next up list, removed cards gone, pinned notes open Notes). One passed on the automatic retry after a simulator launch timeout. |
| Screenshots | ✅ run 45933732112 |
| Signed release + TestFlight upload | ✅ **Build 16 uploaded** (run 45937139738). It adds a one-line header fix (the next shift's time no longer breaks across lines) made after the test run; the archive compiled it. |

## Cloud Mac (GitHub Actions) — 2026-11-25 (builds 13 and 15)

Runner `macos-26-intel` · **Xcode 26.6** · simulator **iPhone 17 Pro, iOS 26.5**. SwiftLint (`--strict`) passes on both.

| Suite | Build 13 (audit stages 1–4) | Build 15 (stage 5) |
|---|---|---|
| **Compile:** app, widget, Watch app, unit and UI test targets | ✅ run 45699962001 | ✅ run 45712885487 |
| **SecondBrainCoreTests** (engine) | ✅ 177 / 177 | ✅ 184 / 184 (adds season events, temperature limits, list sharing) |
| **SecondBrainTests** (SwiftData integration) | ✅ 30 / 30, including the schema frozen against the entity hashes of builds 1–12 and a store written by the old schema reopening with its data | ✅ 34 / 34, adding the V1 → V2 upgrade, check-offs and season events in backups, and Home loading a year of history (5,000 tasks) in under 0.5 s |
| **SecondBrainUITests** (end-to-end) | ✅ 17 / 17 (run 45711795502). The first run failed only the Huddle test, which checked for the share row without scrolling to it; the test now scrolls. | ✅ 19 / 19 (run 45712885487), adding your own season event and a reading outside the standard becoming a task. Two passed on the automatic retry: a simulator launch timeout, and a text field that hadn't taken focus yet (the test now taps it first). |
| **Screenshots** | ✅ 24 screens (run 45711800286) | ✅ 24 screens (run 45720125479), on the `screenshots` branch |
| **Signed release + TestFlight upload** | ✅ **Build 13 uploaded** (run 45711804343) | ✅ **Build 15 uploaded** (run 45724807791). The first try (run 45720129169, which would have been build 14) stalled in the archive step for over 30 minutes with no output and was cancelled; the retry archived in 8 minutes. Build numbers follow run numbers, so there's no build 14. The archive step now stops after 30 minutes and streams its progress. |
| **On-device checks** | ⏳ See the manual checklist below, plus: Home's greeting after midnight, Delete all data removing the Files backups, a widget checkbox clearing its reminder | ⏳ Plus: the database upgrade on a phone that has real data, a check-off saved and restored, the widget's next-shift arrow |

## Cloud Mac (GitHub Actions) — 2026-11-25 (Coach Spark, build 12)

Runner `macos-26-intel` · **Xcode 26.6** · simulator **iPhone 17 Pro, iOS 26.5**. Workflow: `.github/workflows/build.yml`.

| Suite | Result |
|---|---|
| **Compile:** app, widget extension, Apple Watch app, unit-test and UI-test targets (Debug, simulator) | ✅ **Succeeded** (run 45551404403) |
| **SecondBrainCoreTests**: 176 engine tests, including holidays, the fiscal week, Season Planner prep dates, store terms, team hand-offs, privacy notes, roles, importing notes, Standards (built-in temperatures match the FDA Food Code, 21 CFR 115.50 and USDA values; search filters lists; your own lists; old guides become process lists once), scanned text, walk notes, floor walks, shift handoffs, weather alerts, huddles, the shift timeline, team lead lists, weekly recaps and What's next | ✅ **176 / 176 passed** |
| **SecondBrainTests**: 24 SwiftData integration tests (in-memory store) | ✅ **Passed** (`TEST EXECUTE SUCCEEDED`, run 45551404403) |
| **SecondBrainUITests**: 16 end-to-end tests (in-memory store, fictional data) | ✅ **16 / 16 passed** (run 45556141257). The tests cover: Quick Capture, ambiguous captures, the privacy note, the Matrix, End My Shift, the weekly planner, Store Terms, the Season Planner, Import notes (from More tools), editing the schedule, notes on Home, Standards (food temperatures and sources, a process step to a task, your own temperature list), the floor walk, and the huddle. In the first run, 3 failed: one simulator launch timeout, Import notes sitting below the half-height More tools sheet (the sheet now opens full height), and a floor walk toast that disappeared before the slow simulator read it (the test now checks the task itself). The rerun passed all 16. The Apple Watch app, scan, speech, weather location and the Live Activity need real devices, so they're covered by compile checks and engine tests only. |
| **Screenshots** | ✅ 24 screens (run 45556193538), on the `screenshots` branch |
| **Signed release + TestFlight upload** | ✅ **Build 12 uploaded** (run 45559615273). Apple processes it before it shows in TestFlight. |
| **On-device checks**: notifications in each app state, widgets, Siri, Face ID, speech | ⏳ After installing from TestFlight. See the manual checklist below. |

## Linux build environment — 2026-11-25

| Check | Result |
|---|---|
| Engine tests (Swift 5.10.1, Linux) | ✅ 176 / 176 |
| `swiftc -parse` on all app, widget and test files | ✅ 66 files |
| Project validation (`scripts/validate_project.py`) | ✅ |

## Engine tests (passed)

All of these use a fixed clock (Monday 23 Nov 2026, 10:00 Central) so they're deterministic.

**CaptureParserTests** (25 passed)

- ✅ `testCheckResultsThursday` — Check results thursday
- ✅ `testCheckWithJohnTomorrow` — Check with john tomorrow
- ✅ `testCommonWordsAreNotNames` — Common words are not names
- ✅ `testDairyBeforeFriday` — Dairy before friday
- ✅ `testEmptyInput` — Empty input
- ✅ `testEndOfShift` — End of shift
- ✅ `testExplicitCalendarDate` — Explicit calendar date
- ✅ `testExplicitPrefixes` — Explicit prefixes
- ✅ `testExplicitTime` — Explicit time
- ✅ `testFollowUpWithSarahNextWeek` — Follow up with sarah next week
- ✅ `testInThreeDays` — In three days
- ✅ `testKnownAssociateIsNotFlagged` — Known associate is not flagged
- ✅ `testNoDateMeansNoDate` — No date means no date
- ✅ `testOperationalIssueDetected` — Operational issue detected
- ✅ `testPassedTimeRollsToTomorrowWithWarning` — Passed time rolls to tomorrow with warning
- ✅ `testPastCalendarDateRollsToNextYearWithWarning` — Past calendar date rolls to next year with warning
- ✅ `testRecurrenceVariants` — Recurrence variants
- ✅ `testRecurringWithTimeSchedulesNextFutureOccurrence` — Recurring with time schedules next future occurrence
- ✅ `testRelativeMinutes` — Relative minutes
- ✅ `testRemindEveryMondaySafety` — Remind every monday safety
- ✅ `testReminderWithoutTimeAsksForOne` — Reminder without time asks for one
- ✅ `testSameWeekdayIsFlagged` — Same weekday is flagged
- ✅ `testSarahNeedsHelpTalkTomorrow` — Sarah needs help talk tomorrow
- ✅ `testTalkToOvernightCoach` — Talk to overnight coach
- ✅ `testTimeWithoutMeridiemIsFlagged` — Time without meridiem is flagged

**CommitmentDetectorTests** (2 passed)

- ✅ `testFindsCommitmentsInMeetingNotes` — Finds commitments in meeting notes
- ✅ `testPlainProseYieldsNothing` — Plain prose yields nothing

**EisenhowerClassifierTests** (13 passed)

- ✅ `testAssociateDevelopmentIsScheduled` — Associate development is scheduled
- ✅ `testDeadlineAloneDoesNotMakeSomethingImportant` — Deadline alone does not make something important
- ✅ `testFollowUpCommitmentIsImportant` — Follow up commitment is important
- ✅ `testImmediateHazardIsDoFirst` — Immediate hazard is do first
- ✅ `testLowValueWorkIsEliminateCandidate` — Low value work is eliminate candidate
- ✅ `testManualClassification` — Manual classification
- ✅ `testMarketVisitPrepIsImportant` — Market visit prep is important
- ✅ `testQuadrantFlags` — Quadrant flags
- ✅ `testReasonsExplainTheSuggestion` — Reasons explain the suggestion
- ✅ `testSafetyIsImportantEvenWhenMarkedLowPriority` — Safety is important even when marked low priority
- ✅ `testSafetyWithDistantDeadlineStaysImportant` — Safety with distant deadline stays important
- ✅ `testUrgencyEscalationIsOnlyASuggestion` — Urgency escalation is only a suggestion
- ✅ `testUrgentWordsRaiseUrgency` — Urgent words raise urgency

**NotificationPlannerTests** (9 passed)

- ✅ `testCompletedAndPastItemsAreNotScheduled` — Completed and past items are not scheduled
- ✅ `testDailyBriefingsSkipPastTimes` — Daily briefings skip past times
- ✅ `testDateOnlyTaskGetsEndOfShiftNudge` — Date only task gets end of shift nudge
- ✅ `testDisabledCategories` — Disabled categories
- ✅ `testFollowUpTitleNamesThePerson` — Follow up title names the person
- ✅ `testPrivacyHidesTitles` — Privacy hides titles
- ✅ `testReminderAtDeadlineSuppressesDuplicateDeadlineAlert` — Reminder at deadline suppresses duplicate deadline alert
- ✅ `testReminderDeadlineAndOverdue` — Reminder deadline and overdue
- ✅ `testRespectsIOSPendingLimit` — Respects i o s pending limit

**PlanningTests** (12 passed)

- ✅ `testBriefingText` — Briefing text
- ✅ `testCarryForwardDay` — Carry forward day
- ✅ `testChosenTopPrioritiesWin` — Chosen top priorities win
- ✅ `testDayAgendaSections` — Day agenda sections
- ✅ `testPriorityRankerPrefersSafetyAndOverdue` — Priority ranker prefers safety and overdue
- ✅ `testRescheduleEarlierIsNotPostponement` — Reschedule earlier is not postponement
- ✅ `testRescheduleKeepsTimeAndShiftsReminder` — Reschedule keeps time and shifts reminder
- ✅ `testSchedulingAnUndatedTaskUsesDefaultReminder` — Scheduling an undated task uses default reminder
- ✅ `testShiftReview` — Shift review
- ✅ `testSnoozeOptions` — Snooze options
- ✅ `testUnfinishedWorkNeverDisappearsOvernight` — Unfinished work never disappears overnight
- ✅ `testWeeklyReview` — Weekly review

**RecurrenceTests** (12 passed)

- ✅ `testCodableRoundTrip` — Codable round trip
- ✅ `testDaily` — Daily
- ✅ `testEndDateStopsSeries` — End date stops series
- ✅ `testEveryOtherWeek` — Every other week
- ✅ `testEveryThreeDays` — Every three days
- ✅ `testMonthlyClampsToShortMonths` — Monthly clamps to short months
- ✅ `testNextOccurrence` — Next occurrence
- ✅ `testNoOccurrenceBeforeAnchor` — No occurrence before anchor
- ✅ `testOccurrenceKeysAreStable` — Occurrence keys are stable
- ✅ `testSpecificWeekdays` — Specific weekdays
- ✅ `testSummaries` — Summaries
- ✅ `testWeekdaysOnlySkipsWeekend` — Weekdays only skips weekend

### What the brief's examples produce

| Capture | Result |
|---|---|
| "Check with John tomorrow about his schedule." | Follow-up · **John** (new → confirm) · due tomorrow · reminder 7:00 AM (default, shown) · People |
| "Make sure dairy is cleaned up before Friday." | Task · **Dairy** · due **Thursday** ("before Friday → due Thu") · Q2 Schedule |
| "Follow up with Sarah about her availability next week." | Follow-up · **Sarah** · due next Monday · **flagged**: "next week" has no day |
| "Check VizPick results Thursday." | Task · due Thursday · Admin & Results · important · no person invented |
| "Remind me every Monday to review safety observations." | Reminder · **Every Monday** · Safety · always important |
| "Talk to the overnight Coach about the freight backlog." | Follow-up · role **Overnight Coach** · Freight · no date invented |

## Integration tests (run in Xcode)

`Tests/UnitTests/PersistenceTests.swift` uses an isolated in-memory SwiftData store and covers:
capture → follow-up + associate + interaction history · reuse of a known associate · Inbox saves raw text without inventing anything · idea → note · recurring capture → a week of occurrences, no duplicates on re-run · deleted occurrences aren't recreated · pausing removes only future untouched occurrences · complete / reopen / history · postponement counting · carry-forward (completed work untouched, nothing discarded) · manual quadrant override sticks and is logged · delegation awaits confirmation · Top 3 limit · checklist item → task · snooze · **backup round-trip** (export → restore into an empty store → identical counts and relationships, and a second restore is a no-op) · notification plan from real models.

`Tests/UITests/SecondBrainUITests.swift` launches with `-uiTesting -sampleData` (in-memory store, fictional data) and covers: Quick Capture saving a task · an ambiguous capture requiring **Confirm & Save** · four quadrants in the Matrix · End My Shift with Carry Forward · the weekly planner.

## Manual device checklist

| Area | Check |
|---|---|
| Capture | Type a capture and press Return: it saves in about 5 s. Mic: speak a capture and watch it transcribe ("on-device" shown when supported). |
| Ambiguity | "Follow up with Dana next week" shows Check before saving and Confirm & Save |
| Notifications (open) | A banner appears while the app is in the foreground |
| Notifications (background / suspended / closed) | Capture "test in 2 minutes", then background the app, lock the phone, or force-quit. The alert arrives each time. |
| Restart recovery | Restart the iPhone with reminders pending. They still fire. |
| Actions | Mark Complete from the lock screen completes the task (check in app). Snooze 15 Minutes re-alerts. Open Task opens the detail. |
| Widgets | Each family shows real tasks. The medium widget checkbox completes a task. Tapping opens the right screen. |
| Lock Screen | Rectangular shows the next reminder. Circular shows the priority count. |
| Siri | "Add a task to Second Brain" then "check the backroom tomorrow" gives a confirmation with the date |
| Accessibility | Settings › Accessibility › Larger Text at max: lists wrap, buttons remain reachable. VoiceOver: rows read as a single element, with labels on icon buttons. |
| Dark / Light | Settings › Appearance changes the whole app |
| Face ID | Turn on app lock, background the app, return: it's locked, and Face ID unlocks it |
| Backup | Export, Delete all data, Restore: everything comes back |

## How to reproduce

```bash
cd Packages/SecondBrainCore && swift test       # engine tests
python3 scripts/validate_project.py              # project structure
xcodebuild test -project SecondBrain.xcodeproj -scheme SecondBrain \
  -destination 'platform=iOS Simulator,name=iPhone 16'   # everything (on a Mac)
```
