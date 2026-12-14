# TickTick calendar and event management (as of late 2026)

Coverage note: a limited research pass (about 15 calls). Official help pages were fetched where they exist; third-party sources are flagged. The web app needs sign-in and was not opened. Several questions had no public documentation and are listed under Gaps.

## Calendar views and what can be done in each

### Takeaway
Year (added in v8.0, Jan 2026), Month, Week, Day and a desktop-only Multi-week view are confirmed. Mobile also has List and 3-Day. No documented "Agenda" view on desktop beyond the mobile List. Drag gestures documented: create by drag, move, extend, duplicate, batch.

### Cited Findings
- Year view with optional heatmap of task density, enabled under Calendar > View Options > Style (v8.0, Jan 8; year not stated on page but matches Jan 2026 coverage) — [TickTick What's New](https://help.ticktick.com/articles/7082552170989486080); [AlternativeTo](https://alternativeto.net/news/2026/1/ticktick-8-0-adds-suggested-tasks-improved-yearly-monthly-views-and-customization-options)
- Clicking a date in Year view previews that day's tasks without switching views (entry dated Jun 3) — [TickTick What's New](https://help.ticktick.com/articles/7082552170989486080)
- Month and Year heatmap exist; "Modern" calendar style added in v8.0 — [TickTick What's New](https://help.ticktick.com/articles/7082552170989486080)
- Month view: press and hold the start date and drag to the end date to create a multi-day task; navigate with arrow keys or nav arrows on desktop; double-click the month title or press Today to return to current month — [Month View help](https://help.ticktick.com/articles/7055782128335716352)
- Month view mobile: pinch/spread to show fewer weeks with more task detail; "Reset to Default" restores — [Month View help](https://help.ticktick.com/articles/7055782128335716352)
- Day and Week views have a time grid for hourly time blocking; Multi-week view chosen from the top-right, user picks number of weeks, desktop only — [TickTick calendar workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- A third-party article lists 5 views: List (mobile only), Day, 3-Day (mobile only), Weekly, Monthly (older; predates Year view) — [Medium](https://medium.com/productivity-positivity/be-a-master-of-time-management-with-ticktick-calendar-1c6a943f313b)
- Desktop view switching: D, W, M or 1, 2, 3 — [TickTick blog quickstart](https://blog.ticktick.com/2020/11/30/ticktick-calendar-quickstart/), [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Drag a task to change date or time (long-press then drag on mobile); drag a block edge to extend across days; drag unfinished tasks into today to roll over; click-drag across a time range to create a duration task; click a date to create an all-day task — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Hold Option (Mac) or Command to drag-duplicate a task to another date, copying details; Ctrl/Cmd multi-select for bulk date, tag, list, priority edits — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Inline quick-add tokens when typing a task name in calendar: ~ list, ! priority, # tag — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Batch operations: Ctrl/Cmd-click or drag-select multiple tasks, reschedule by dragging or right-click menu; Windows and Web only, drag-and-drop not supported on macOS (at time of page) — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Postpone: select multiple tasks and click Postpone to shift their scheduled times at once; Windows and Web — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- "Show with Task" (right-click the calendar module) shows the task list beside the calendar to drag tasks in — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)

### Inferences
- A local-first planner can map to: Year (heatmap), Month, Week, Day, N-week; Agenda is a mobile List concept only.
- Right-click context menu exists (batch reschedule) but its full item list was not found.

### Gaps
- No official source for Agenda view on desktop, Multi-day (N-day) on desktop, or resize-by-edge in the timed grid (only "drag edge to extend across days" is documented).
- Double-click behaviour not documented in the fetched pages.

## Items shown in the calendar; Arrange Tasks panel

### Takeaway
Tasks, check items, habits, focus records, countdowns and subscribed events each have a View Options toggle. Unscheduled tasks live in the Arrange Tasks panel (undated tasks), drag onto a date.

### Cited Findings
- View Options toggles: Show Details (time, list), Show Completed (also shows completed tasks, habits, subscribed events), Show Check Items, Show All Repeat Cycles (earlier "Show Future Cycles"), Show Habit, Show Focus Records — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Show Countdown displays Countdown dates — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Habits and countdowns can use one fixed colour or a unique colour each — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Arrange Tasks: lists tasks with no due date; swipe left to open (mobile), filter lists button, long-press and drag onto a date, drop on "x" to cancel (2018 iOS/Android posts, mobile; may have changed) — [TickTick blog iOS](https://blog.ticktick.com/2018/08/10/arrangetasks4ios/)
- On web it is reached from the "..." menu at top-right of the calendar — search snippet from TickTick blog posts, [Android post](https://blog.ticktick.com/?p=42) (2018; uncertain today)

### Inferences
- Subtasks as separate calendar items are not documented; only "check items" (checklist) display is toggleable.

### Gaps
- How subtasks render separately; how an undated task's duration is chosen when dropped into a time grid.

## Time model: all-day, multi-day, duration, time zones

### Takeaway
Tasks support all-day, date range (multi-day), and timed duration; time zone is optional per task with Fixed vs Floating.

### Cited Findings
- Click a date for all-day task; drag time range for duration task; drag across days for multi-day — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide), [Month View help](https://help.ticktick.com/articles/7055782128335716352)
- Time Zone must be enabled in Date & Time settings; then Fixed (time follows the zone you are in) or Floating (same wall-clock time wherever you are) — [20 Lesser-Known Features](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/) (2020; the Fixed description in the source is loosely worded)
- Additional Time Zone columns: up to five including current, each with label and icon — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Hidden hours default 0-7:00 and 21-24:00; click hidden slot and drag to choose hidden hours — [20 Lesser-Known Features](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/) (2020)

### Gaps
- Default durations, snapping granularity, time-zone-per-end-time not documented in sources found.

## Events vs tasks; subscribed calendars

### Takeaway
Supported subscription types: Local (device), Google, iCloud, Outlook, Exchange, CalDAV, URL. Google "subscribe" is two-way (add/modify/delete events in TickTick); Google "integrate" maps events to tasks. Native events without an external calendar not found.

### Cited Findings
- Supported types list — [Calendar Subscriptions](https://help.ticktick.com/articles/7055781614550253568)
- Google, Subscribe: events show as calendar events and sync both ways; can add, modify, delete in TickTick — [Google Calendar help](https://help.ticktick.com/articles/7055781593733922816)
- Google, Integration: timed TickTick tasks appear in Google Calendar and events come back as tasks in the chosen list; integrated list cannot be modified, must reintegrate; limits include up to 3 accounts / 9 calendars (page also says one integrated at a time: unclear); Working Location, Out of Office, and past events do not sync bidirectionally; title shortcuts " !1", " #tag", " ~list" apply on sync; versions Windows/Mac/Web 5500+, mobile 7200+ — [Google Calendar help](https://help.ticktick.com/articles/7055781593733922816)
- Subscribed events appear in sidebar "Subscribed Calendars"; local calendars per-calendar display: Show, Show only in calendar, Hide (Android, iOS, Mac only) — [Local Calendar](https://help.ticktick.com/articles/7209482814528421888)
- Outlook: OAuth via Settings > Import & Integration > Calendar; Exchange: account and password — [Exchange](https://help.ticktick.com/articles/7209387581639753728)
- Outbound: Settings > Integrations & Import > subscribe to TickTick, enable URL, choose list, paste link into Google/Outlook — [Subscribing to TickTick](https://help.ticktick.com/articles/7055781574649839616)

### Inferences
- Event vs task: subscribed events are a separate item type from tasks; integration converts to tasks.

### Gaps
- Editability and sync direction for Outlook, Exchange, iCloud, CalDAV, URL (URL feeds are conventionally read-only; unconfirmed). Recurring-event edit choices, invitations/guests, meeting links, location, travel time not documented in fetched pages. Pro-plan gating not confirmed.

## Display settings, filter, navigation

### Cited Findings
- Colour by list, tag or priority — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Style: Modern or Classic, item icons toggle, Alt/Option shows icons temporarily — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- Filter: icon top-left of calendar or "Filter View Range" — [Calendar View Options](https://help.ticktick.com/articles/7055782085826445312)
- First day of week Sunday/Monday/Saturday; customisable start of first week of year — [20 Lesser-Known Features](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Today button / double-click month title returns to today — [Month View help](https://help.ticktick.com/articles/7055782128335716352)

### Gaps
- Not found: lunar calendar, holidays, week numbers (only a TidBITS mention, unverified), hide weekends, hour height, current-time line, font size, mini month, go-to-date, calendar search.

## Reminders, plan your day, export

### Cited Findings
- Plan Your Day: step through overdue and today tasks one by one, reschedule, complete, or delete (mobile) — [20 Lesser-Known Features](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Print: Ctrl+P; shortcuts dialog Ctrl+/ ; task date keys Tab+D, Tab+0/1/2/3 — [tutorialtactic](https://tutorialtactic.com/blog/ticktick-shortcuts/) (third party)
- Subscribe URL to publish tasks to external calendars — [Subscribing to TickTick](https://help.ticktick.com/articles/7055781574649839616)

### Gaps
- Default reminders for all-day vs timed, snooze, daily briefing, agenda widget, share-as-image, import: no official source found. iCal feed contents and refresh interval not documented in the page fetched.

## Keyboard shortcuts in calendar
- Confirmed: D/W/M (or 1/2/3) view switching; arrow keys navigate months; Ctrl/Cmd multi-select; Option/Cmd drag duplicates; Option shows checkboxes — [workflows guide](https://ticktick.com/resources/article/7340680464711024640/calendar-workflows-guide)
- Full calendar shortcut list: not found (open Ctrl+/ in app).

---
Distill Block
- Overwatch: TickTick calendar feature facts with sources and gaps.
- Input: none.
- Processing & Cost: low; about 15 web calls.
- Output & Goal: reference for building a local-first planner calendar.
