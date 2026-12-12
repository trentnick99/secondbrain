# Roadmap

## Shipped

- **Builds 1–12:** capture, the Eisenhower Matrix, follow-ups, End My Shift, recurring tasks, notifications, widgets, Siri and Shortcuts, the Season Planner, Store Terms, Standards, Floor walk, Huddle, Shift timeline, the Live Activity, the Apple Watch app, the Off duty Focus filter and the rename to Coach Spark.
- **Build 13 (audit stages 1–4):** complete backups (lists, schedule, role and settings) and a delete that removes them too; one sheet at a time, so deep links always open; one save path that shows a message when a save fails; a Home clock that stays current; the AI briefing removed; Settings holds settings only; End My Shift with Carry all at the top and swipe actions; cosmetic fixes for large text and edge fades; SwiftLint in CI; the shipped database schema frozen with tests.
- **Build 15 (audit stage 5):** Standards check-offs with readings and a task for a miss; sharing lists as text; your store's own season events with prep steps; Sort all for the Inbox; a move-to-next-shift button on widgets; check-offs and season events in backups; Home loads only open and recently finished tasks, so a year of history doesn't slow it; the first database upgrade (V1 → V2), covered by tests.
- **Build 16:** a calmer Home that fits on about one screen: one line of counts, one status line, compact tools, today's top 3, a single Next up list of five, and pinned notes. Reminders, My area, the week, season events and finished work stay in Tasks, the planner and the Season planner.
- **Build 17:** Capture catches "due today" wording (ASAP, this shift, before close, before lunch, before the truck, tdy, safety hazards) and says why; the Eisenhower matrix is removed in favor of due date, time and priority.
- **Build 19:** photos in notes, shown only inside the open note.
- **Build 20:** photo buttons in Capture while writing a note, not only in a saved note.
- **Build 21:** a camera button in Capture's bottom bar for any capture; photos on tasks as well as notes.
- **Build 22:** the Planner tab for Stock 1 and CAP 2, with schedule screenshot import, time blocks and areas.
- **Build 23:** screenshot import reads the Roster and Schedule screens (status dots, avatar initials, job titles, a time column beside the name).
- **Build 24:** an assignment for the day on each person, with quick picks, and a call-off mark that takes them out of the day's blocks.
- **Build 25:** key tasks by job: a list of key tasks for each job (like Stocking 2 TA), a job on each person, and only their job's key tasks offered for their assignment. Screenshot import picks up job titles.
- **Build 26:** jobs can be fixed on the import screen, and a checkbox adds new names to Associates with their job as the role.
- **Builds 37–38:** Left early (with cover for the rest of their work) and coverage goals in the Planner; your own start-of-shift steps with a widget and a Watch section; Settings search; setup files open straight from AirDrop, Files and Share; App Lock now covers open sheets.
- **Build 36** (five-area pass, plus a SwiftUI review): opening a task inside a sheet pushes it there, and a notification, widget or Siri route waits while Capture, Import notes or the Huddle has unsaved text; Capture and Import ask before discarding and can't be swiped away with text in them; 44 pt floor walk and widget buttons (widget ones show a check once tapped); VoiceOver can complete a task or move it to the next shift from any task row, and hears the Undo; the task planner is now **My day and week**; Plan the day, Check in and Timeline are buttons on the Planner instead of in More; Capture is Home's main button except near the end of the shift; text-size fixes on the day strips and Capture bar; darker amber in light mode; appearance follows the iPhone by default. Also: Who can run what, Cover a call-off, Give a task to several and progress counts in the Planner; Undo, Reschedule and Select several in Tasks, plus "Already on your list" and date chips in Capture; the shout-out log and the Start your shift card; starter packs by area, shorter onboarding, the last-talked line, swipe actions in People and note templates; Share your setup, Move to Next Shift on reminders, Watch quick task and actions, and new Shortcuts actions.
- **Build 35:** **No date? Due today** now covers Quick Capture (a switch right under the preview), Siri capture and **Found in this note**, not just Import notes; the setting moved near the top of Settings as **Capture & import**.
- **Build 34:** **Stop repeating…** on a repeating task itself (the task screen, and long-press in Tasks and on Home), which also clears the week's copies made ahead; **Delete and stop repeating** when deleting one; unpin or delete pinned notes from Home; and an optional **Due today if no date** for imported notes.
- **Build 33** (build 32's upload stalled at Apple and was redone): mid-shift check-in (done or behind, on the iPhone and Watch, with an optional reminder), Plan the day suggestions, coverage timeline, day templates, and Siri and Shortcuts for the Planner.
- **Build 31:** Planner heads-up warnings (every-day key tasks, nothing to do, lunches, carried work), suggested and usual assignments, copy from another day, week view with short days, all teams today, the Planner now widget for the Lock and Home Screens and the Watch, a close-out reminder before shift end, and a printable PDF of the day.
- **Build 30:** import several schedule screenshots at once, each filed under the day in its heading; close out the day (what each person finished) with unfinished work carried to the next day's plan and, if you like, your tasks; the huddle includes each team's day from the Planner.
- **Build 29:** Planner teams follow your role (a GM area and GM coach, Fresh, Food and the rest) and can be edited; times without AM/PM are read by when a team works, including overnight; Associates imports people from any area's screenshot with their title, role group and area, and groups people by area.
- **Build 28:** **More › Add to Associates** adds everyone on the day at once, and the import screen's Associates checkbox moves to the top.
- **Build 27:** screenshot import fixes: someone marked Absent at the top no longer takes the next person's time (who was then missing), and a job title read on the same line as the time is kept.

## Next

1. **On-device pass** with the manual checklist in [TEST_RESULTS.md](TEST_RESULTS.md): notifications (open, background, closed, restart), widgets, Face ID, the Watch, the Live Activity, and upgrading a phone that has real data.
2. **SwiftData history for widget writes:** use `ModelContext` history (iOS 18) so tasks completed or moved from a widget appear immediately in an already-running app.
3. **Snapshot tests** for key screens at large text sizes, in dark and light.
4. **iCloud sync:** turn it on in a build and test it across two devices before offering it.

## Near term

- **Start-of-shift checklist:** safety walk, huddle and freight check that you can tick off from a widget.
- **Check-off history:** a week of readings per list, and a reminder to take readings at set times.
- **Smarter capture:** learn your phrasing, such as department nicknames and common people, and suggest categories from past choices. All on the phone, with rules, not AI.
- **Follow-up templates:** common requests like schedule questions, PTO and training, with prefilled commitments.
- **More widget actions:** snooze from the medium and large widgets.

## Later

- **iPad and Mac (Designed for iPad)** layouts for weekly planning at a desk.
- **Watch complications** and voice capture from the wrist.
- **Two-way calendar sync** for planned work blocks.
- **Localization** (Spanish first), including the capture parser's vocabulary.
- **Shared lists** between coaches via CloudKit sharing, keeping the same privacy rules.
