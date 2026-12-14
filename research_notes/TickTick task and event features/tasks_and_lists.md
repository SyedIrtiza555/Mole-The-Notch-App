# TickTick tasks and lists (research as of Dec 2026)

Method note: help.ticktick.com is a JS app, so article pages mostly could not be fetched directly. Most official-doc findings below come from a third-party text dump of the TickTick help center ([docingest dump](https://docingest.com/markdown/help.ticktick.com.md)), read in 100k-character slices; only about 70% was read and the dump is undated, so treat items as "current help center, date unverified". No sign-in or account creation was used.

## Task fields and premium status

### Takeaway
A task has title, Markdown description, check items (each can have its own reminder), subtasks up to 5 levels, 4 priority levels, tags, list/section, date/time/duration, time zone mode, multiple reminders, repeat, progress, attachments, comments (shared lists), pin, Won't Do. Premium gating is partly documented: attachment limits, shared-list member limits and some views are confirmed; the exact numeric task/list caps are conflicting.

### Cited Findings
- Priority has four levels: High, Medium, Low, None. Duration can be set within one day (e.g. 9:00-12:00) or across multiple days using All Day. Tasks can be pinned to the top, marked Won't Do (kept in the Won't Do list, can be restarted). Body text supports Markdown; check items can each have their own reminder. Other actions: Create Duplicate, Save as Template, Task Activities (change history), Convert to Note/Task, Start Focus, bulk assignment via list "..." > Select. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Multilevel tasks: up to 5 nesting levels; subtasks support the same features as normal tasks; subtasks cannot be created inside smart lists such as Today or Next 7 Days (works in Inbox and regular lists); sorting is only within the same level. Progress: if a task has both check items and subtasks, only check items drive progress; parent auto-completes when all check items are done. Parent link set or removed via task menu, drag, or multi-select. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Hierarchy: Folder > List > Section > Task > Subtask. Create a subtask by dragging a task slightly right under another; drag back to unlink. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Time zone is an opt-in setting (Date & Time): Fixed Time Zone (task time shifts with your location relative to a chosen city) or Floating Time (same local time everywhere). — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Progress percent: set via a status bar (mobile long-press the task time then swipe; desktop click the line under the time in task detail). — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/) (older; may have changed)
- Estimated Pomodoros / duration: task detail "..." > Start Focus > Estimation; actual time shown after completion. — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Task link: copy from "..." menu and paste into another task's description. — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Attachments: max 20 per task; file size 10 MB free / 20 MB Premium; uploads per day 1 free / 99 Premium. Shared list members: 1 free / 29 Premium per list; only list owner needs Premium; permissions are editable, commentable, read-only. Location reminders on iOS and Android only. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Numeric caps are contested: ClickUp review says free = 9 lists, 99 tasks per list; GetApp lists Premium = 299 lists, 999 tasks per list, 199 subtasks per task, up to 5 reminders per task; another source says free allows 2 reminders per task. — [ClickUp review](https://clickup.com/learn/topic/task-management/tools/ticktick/); [GetApp](https://www.getapp.com/collaboration-software/a/ticktick/) (via search snippet); Lark says Premium is unlimited — [Lark](https://www.larksuite.com/blog/ticktick-pricing)
- Premium price about $35.99/year or $2.99/month (several sources; one outlier $27.99/yr). Reviewers say custom smart lists/filters, multiple calendars, calendar views beyond List, location reminders, habit stats, themes are Premium. — [Capterra via search](https://www.capterra.com/p/170641/TickTick/pricing/); [ClickUp review](https://clickup.com/learn/topic/task-management/tools/ticktick/)
- Notes: notes have no completion state, can have dates, reminders, tags and templates; "Convert to Note" keeps the item in its list; tasks with subtasks cannot be converted. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)

### Inferences
- Model nesting as a parent_id with depth <= 5 and a "check items" array separate from subtasks (check items are lightweight, with optional reminders).
- Time zone should be an optional per-task flag (fixed zone id vs floating).

### Gaps
- Exact per-field premium gating (e.g. whether duration, comments, subtasks above a cap are gated) not confirmed from official source.
- Whether "start date" and "due date" are separate fields (vs start + end of a date range) is not documented in what I read; the docs describe date, time, duration. Unknown.

## Lists, folders, sections, list types, archive, hide options

### Takeaway
Folders hold lists, lists hold sections, sections hold tasks. Lists can be task or note type, have a name, colour, emoji-prefix icon, folder and display settings. Archive exists for shared lists ("archive together with members") and countdowns/habits.

### Cited Findings
- Create a list via sidebar "Add List" with name and colour; icon via the control next to the name. An emoji at the start of a name becomes its icon. — [MakeUseOf](https://www.makeuseof.com/guide-to-organizing-tasks-in-ticktick/); [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Folders: create by dragging one list onto another or from the list edit page; ungroup via swipe/long-press (mobile) or right-click (desktop). Folders are one level only. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [MakeUseOf](https://www.makeuseof.com/guide-to-organizing-tasks-in-ticktick/)
- Backgrounds: follow theme, solid, gradient, image; Completed, Won't Do and Trash do not support backgrounds; list backgrounds are mobile only per one passage. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- List types: regular task list and note list. Sections: custom sections only in regular lists, not smart lists; section can be moved to another list as a whole; deleting a section offers delete with tasks or move tasks elsewhere. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Archive: members with edit permission can use "Archive together with other members" when a project ends; macOS did not support archive sync at time of that text. Countdowns and habits also have archive vs delete. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Smart-list visibility per list: Show, Hide, Show if not empty (only while it has unfinished tasks). Inbox cannot be hidden or deleted. Managed in Settings > Smart List (web/desktop) or Manage > Smart Lists (mobile). — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Today, Tomorrow, Next 7 Days, Inbox cannot be shared. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)

### Inferences
- "Hide in smart list" per regular list was asked about; I found no confirmation of a per-list toggle for excluding a list's tasks from Today/Next 7 Days other than the calendar "filter view range". Treat as unverified.

### Gaps
- List type switch behaviour and whether lists can be archived outside shared context: not found.

## Smart lists (exact rules)

### Takeaway
Built-in: All, Today, Tomorrow, Next 7 Days, Assigned to Me, Won't Do, Completed, Inbox (plus Summary, Trash). Exact filtering rules, including overdue in Today, were not confirmed from official text.

### Cited Findings
- List of built-ins: All, Today, Tomorrow, Next 7 Days, Assigned to Me, Won't Do, Completed, Inbox. Summary is enabled via Settings > Functions > Smart Lists > Summary > Show. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- "Plan Your Day" (circle button atop Today) walks through overdue and today's tasks one by one to reschedule, complete or delete; this implies overdue tasks are surfaced alongside Today. — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)
- Smart sections available in list views: time (Overdue, Today, Tomorrow, Next 7 days, Later), priority, tag, list, assignee. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Habits and countdowns can be shown in Today and Next 7 Days. Countdown smart-list display: on the day, 3 days early, 7 days early, always, never. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Summary: filters Date, Lists, Status, Priority (under More); editable text output; saved as templates; grouping and fields selectable. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Suggested Tasks: excludes recurring, already-today and completed. Recently Added (no scheduled time, created today/yesterday), Postponed (rescheduled 2/3/5 times), Long Overdue (created over 7/14/30 days ago), Upcoming (due tomorrow or in 2 days). — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)

### Inferences
- Common user understanding (not confirmed here) is that Today includes overdue tasks; implement as due < now-of-day OR due today, with overdue grouped first. Mark as assumption.

### Gaps
- Official Today/Next 7 Days/Tomorrow rules, whether Next 7 Days includes today and overdue, Trash retention days, Completed ordering: not found.

## Custom filters

### Takeaway
Two modes: normal and advanced; advanced uses AND/OR across lists, dates, priorities, tags with a preview. Rule type catalogue and NOT operator not confirmed.

### Cited Findings
- Create via sidebar "Add" > "Filter" or List Management. Normal filter: by list name, tags, date, other attributes plus keywords. Advanced filter: combine conditions with OR and AND across lists, dates, priorities, tags; "Preview" before saving. Filters appear under lists once enabled in Smart Lists settings. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Kanban and Timeline work on filters (Timeline on regular lists, folders, filters; not smart lists). — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Custom smart lists/filters are Premium per reviews. — [ClickUp review](https://clickup.com/learn/topic/task-management/tools/ticktick/)

### Gaps
- Full rule list (assignee, status, keyword scope, location, "contains/does not contain"), NOT operator, nesting of conditions: not found.

## Tags

### Takeaway
Free feature. Two-level nesting via parent tag, colours, shared across lists, usable as Kanban/Matrix/calendar colour dimension.

### Cited Findings
- Add with # while creating, via task Tags menu, or dragging a task onto a tag. Second-level tags: drag tag under another or set parent in edit page. Editing colour or parent applies to all tagged tasks; deleting a tag removes it from tasks but not the tasks. Reorder by drag; Group & Sort can group by tag. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Multiple tags per task; tags free. — [ClickUp review summary](https://clickup.com/learn/topic/task-management/tools/ticktick/)
- Google Calendar synced events get a default "GCal" tag (customizable). — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)

### Gaps
- Tag merge, "smart" tags (e.g. tag-based smart lists via filter) not confirmed; nesting depth is stated as second level only.

## Views, grouping, sorting, Eisenhower Matrix

### Takeaway
Views per list: List, Kanban, Timeline. Kanban now works on regular lists, smart lists, Inbox, folders, tags; Timeline not on smart lists. Matrix has two default rule modes and is editable.

### Cited Findings
- Timeline: horizontal; day/week/month zoom; undated tasks in a "Schedule/Arrange Tasks" panel to drag in; drag edge to set duration; colour by list, tag or priority; available on regular lists, folders, filters; not on Today/Tomorrow/Next 7 Days. Reviews disagree on whether Timeline is Premium. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [TechRepublic via search](https://www.techrepublic.com/es/article/ticktick-review/)
- Kanban: sections draggable/renamable; editing sections requires sort = Customize; sizes small/medium/large on desktop; Kanban reported free tier. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [Cloudwards via search](https://www.cloudwards.net/ticktick-review/)
- Group and Sort combine for 20+ arrangements; group by time, custom, list, assignee (also tag, priority); sort by date, title, priority, tags, custom. Shared folder lists can group by assignee (mobile). "Hide Completed" and "Show/Hide Details" toggles exist. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [MakeUseOf](https://www.makeuseof.com/guide-to-organizing-tasks-in-ticktick/)
- List view: drag reorder, pin, batch edit (desktop Shift-select, Android long-press); batch actions: date, list, priority, share, merge, delete; swipe actions customizable. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Eisenhower Matrix: enable in Settings > Tab Bar (mobile) or Settings > Features (desktop). Default Rule 1: each of four priorities maps to a quadrant; dragging between quadrants changes priority. Default Rule 2: priority = importance, time = urgency (e.g. today + high -> Urgent & Important; one month later + low -> Not urgent & unimportant). Editor dimensions: List, Tag, Date, Priority, Task. Urgent range example: Today~Tomorrow plus Overdue. Tasks added to Urgent & Important auto-get today and high priority. Quadrants renamable and reorderable; show completed, show check items, sort. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [MakeUseOf](https://www.makeuseof.com/guide-to-organizing-tasks-in-ticktick/)
- Calendar colour options: List, Tag, Priority; hidden time slots default 0-7 and 21-24. — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)

### Gaps
- Exact priority/date bucket defaults in Rule 2 for each quadrant beyond the examples.

## Quick add syntax and smart date parsing

### Takeaway
Typed symbols: # tag, ! priority, ~ list (older source says ^), @ assign (2020 source), * date (2020 source). Smart date parsing sets date/time/reminder and can strip date text from the title.

### Cited Findings
- Enter in the add bar creates task; Shift+Enter adds a description, Command+Enter then creates. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Smart recognition parses dates, times, repeats, early reminders, postponed reminders from text and voice; option to remove or keep date text in the title; Delete key or clicking the recognised time cancels. Ambiguous times resolve to nearest valid time (at 4 PM, "9pm" = 9 PM today). Example: "Meeting at 9 tomorrow"; 2016 blog: "buy ticket tomorrow 8 am" sets tomorrow with 8 am reminder. — [Add Tasks](https://help.ticktick.com/articles/7055782422935240704); [help center dump](https://docingest.com/markdown/help.ticktick.com.md); [TickTick blog 2016](https://blog.ticktick.com/2016/04/12/ticktick-270-a-new-breakthrough-with-city/)
- Syntax: "!" priority, "#" tag, "~" list per MakeUseOf; Google Calendar title syntax uses !1 or !High, #Tag, ~List. — [MakeUseOf](https://www.makeuseof.com/guide-to-organizing-tasks-in-ticktick/); [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- 2020 third-party post lists ^list, #tag, *duedate, @user — [Curtis McHale](https://curtismchale.ca/2020/08/10/ticktick-quick-add-syntax) (fetch returned 403; via search snippet only); official help says priority/attachments/templates also in a dropdown beside the input. — [Add Tasks](https://help.ticktick.com/articles/7055782422935240704)
- Clipboard recognition option: prompts to add a task when clipboard has time info. — [Add Tasks](https://help.ticktick.com/articles/7055782422935240704)
- Defaults: "Task Default" settings (default reminder e.g. on time, 15/30 min before). — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)

### Gaps
- Multi-line paste creating many tasks, exact "!" levels (likely !1-!3 or !high/medium/low), language coverage: not confirmed.

## Repeat rules

### Cited Findings
- Common: daily, weekly, monthly, yearly. Custom: by due date, by completion date, by specific dates (one or many). Yearly "every __ years" not on PC/Mac. End: "Repeat Ends On" date or "After xx times"; common repeats otherwise indefinite. "Only this Recurrence" edit on calendar. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Skip one occurrence: mobile swipe left or desktop right-click; future occurrences cannot be edited until the current is completed. Countdowns support Xth weekday of month. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Completion-date repeat introduced 2013. — [TickTick blog](https://blog.ticktick.com/2013/10/29/repeat-your-tasks-upon-completion-date/)

### Gaps
- Weekdays/workdays presets, nth weekday for tasks, Ebbinghaus repeat: not found in what I read (search found nothing on Ebbinghaus).

## Reminders

### Cited Findings
- Multiple reminders per task, custom time, default under Settings > General > Task Default; "at the end" reminder for tasks with duration; pop-up actions Dismiss, Start Focus, Done, Snooze; ringtones incl. priority ringtone; email notifications on web. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Constant Reminder: repeats until acted on; mobile only; global (Settings > Sounds & Notifications) or per task; per-task overrides global; iOS 26 alarm type bypasses Silent/Focus; snooze duration adjustable; power/volume press snoozes 9 minutes; older iOS cycles 30s on/off for 5 minutes. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Daily Notification (Settings > Sounds & Notifications): daily summary of completed/open tasks at a set time, can skip weekends. — [TickTick blog, 2020](https://blog.ticktick.com/2020/12/08/20-lesser-known-ticktick-features/)

### Gaps
- All-day reminder default time, snooze option list: not found.

## Batch edit, templates, shortcuts, search, undo, statistics

### Cited Findings
- Batch edit and merge: see Views. Templates: Save as Template, and add from template via input dropdown; note templates managed in Settings > Template. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Command Menu Ctrl+K (Windows); "?" lists shortcuts; shortcuts customizable. Sticky notes, global hotkey. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Statistics: Focus Statistics (trends by year/month/week, timeline, time by list/tag/task); Achievements points update daily at 00:00; badges daily cap 50. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)
- Backup and restore via web Settings. — [help center dump](https://docingest.com/markdown/help.ticktick.com.md)

### Gaps
- Global search filters/commands, undo behaviour, task completion statistics (overview), full shortcut table: not found.
