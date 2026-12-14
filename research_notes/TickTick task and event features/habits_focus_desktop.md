# TickTick habits, focus, countdown, notes, summary, statistics, Windows desktop (as of late 2026)

Note: public documentation was thin and mostly 2020-2021 vintage. Many requested details (streak rules, check-in states, countdown display styles, focus break lengths, strict mode, widget list, tray/lock, shortcuts, premium split) could not be confirmed and are in Gaps. Do not treat gaps as absent features.

## Habits

### Takeaway
Habits have a gallery or custom creation (name, icon, encouraging message), per-habit frequency (Daily with chosen weekdays, Weekly with a count, Interval), and a goal of Achieve it all or Reach a certain amount, with Auto/Manual/Complete-all recording. Habit statistics are reported as Premium by a third-party source.

### Cited Findings
- Habit tracker must be enabled: mobile Settings > Tab Bar; desktop avatar > Settings > Functions. — [Help: Start a New Habit](https://help.ticktick.com/articles/7055781878401335296)
- Habit Gallery has 60+ habits in four categories (life, health, exercise, mentality); custom habit = name, icon, encouraging message (the "quote"), then an edit screen. — [Help: Start a New Habit](https://help.ticktick.com/articles/7055781878401335296)
- Detail page menu: Edit, Start Focus, Archive, Delete; Share on mobile only. — [Help: Start a New Habit](https://help.ticktick.com/articles/7055781878401335296)
- Per-habit frequency in the edit page, e.g. three times a week. — [Help: Start a New Habit](https://help.ticktick.com/articles/7055781878401335296)
- Frequency modes: "Daily" then pick weekdays; "Weekly" then pick a count of times per week (blog, 2020). Later an "Interval" option (custom check-in schedule) was added. — [TickTick blog Goal post via search summary](https://www.tumblr.com/ticktickblog/186831194519/ticktick520goal); [Blog: habit 2020](https://blog.ticktick.com/2020/05/22/a-healthier-life-with-ticktick-habit/)
- Goal types: "Achieve it all" (default) or "Reach a certain amount" with a per-habit target (examples: 5 words/day, 2 pages/day). Record modes: Auto (e.g. water), Manual (e.g. reading), Complete all. — [Help](https://help.ticktick.com/articles/7055781878401335296); [Goal blog](https://www.tumblr.com/ticktickblog/186831194519/ticktick520goal) (via search summary; page itself failed to fetch)
- Icon: background colour plus letter or emoji; per-habit Log switch; achieved/unachieved check with time and reason for a miss; text Log with quick emoticons. — [Blog: habit 2020](https://blog.ticktick.com/2020/05/22/a-healthier-life-with-ticktick-habit/)
- Streak display: tap the time to toggle Current Streak vs Total Days; shareable image of persistence days. — [Blog: habit 2020](https://blog.ticktick.com/2020/05/22/a-healthier-life-with-ticktick-habit/)
- Review view splits checked and unchecked habits into separate sections (this is a review grouping, not the Morning/Afternoon/Night section field). — [Blog: habit 2020](https://blog.ticktick.com/2020/05/22/a-healthier-life-with-ticktick-habit/)
- Desktop widgets: Habit Heat Map and Today's Habits. — [Help](https://help.ticktick.com/articles/7055781878401335296)
- Release notes (years not shown on page; recent): habit and countdown custom colours in calendar (v8.0, Jan 8); habit widgets on PC (Mar 9); separate Constant Reminder for habits (Jun 3). — [What's New](https://help.ticktick.com/articles/7082552170989486080)
- Habit tracking statistics listed as a Premium perk by a third-party guide. — [Lark pricing guide](https://www.larksuite.com/blog/ticktick-pricing)

### Inferences
- Model suggestion: habit = {name, icon(colour+glyph/emoji), quote, frequency{type, days|count|interval}, goal{type, amount, unit}, recordMode, startDate, section, reminders[], archived}; check-ins = per-day records with value, status, note, mood.
- Constant Reminder being habit-specific implies multiple reminders per habit exist.

### Gaps
- Check-in states (partial, skipped), streak break rules, monthly rate formula, units list, goal days, start date, Morning/Afternoon/Night section, auto pop-up of log, mood field, archive semantics, calendar/Today display: no accessible primary source.
- Which habit features are premium (only one third-party claim, statistics).

## Focus (Pomodoro / stopwatch)

### Takeaway
Pomo (countdown) and Stopwatch (count-up) modes with switching that keeps task and total time; Pomo can be paused up to three times (2020). Statistics cover Pomos, hours, by list/tag, goal completion.

### Cited Findings
- Modes: Pomo and Stopwatch; switch anytime keeping current task and total time. Pomo pause up to three times per session; stopwatch pause freely. — [Blog: focus 2020](https://blog.ticktick.com/2020/05/06/brand-new-focus-experience-ticktick/)
- White noise: rain, wind, cafe, Storm, Lava, and others; used with Pomo or Stopwatch. — [Blog: focus 2020](https://blog.ticktick.com/2020/05/06/brand-new-focus-experience-ticktick/); [Blog: white noise](https://blog.ticktick.com/2020/11/12/white-noise-productivity-relaxation/)
- Stats: overview, daily, weekly; day/week comparisons of Pomos and hours; time by lists and tags; Pomo goal completion pie; Most Focused Moments; Apple Health sync. — [Blog: focus 2020](https://blog.ticktick.com/2020/05/06/brand-new-focus-experience-ticktick/)
- Focus can start from a habit detail page. — [Help](https://help.ticktick.com/articles/7055781878401335296)
- Web app shows elapsed focus time in tab title (Jun 3 release). Windows mini window can start a Pomodoro. — [What's New](https://help.ticktick.com/articles/7082552170989486080); [Windows page](https://ticktick.com/windows)
- Third-party review mentions premium white noise options. — [Search result summary](https://www.larksuite.com/blog/ticktick-pricing)

### Inferences
- Implement as session records {start, end, type, linkedTaskId|habitId|tag, note}; stats are aggregations.

### Gaps
- Default lengths (commonly 25/5/15 but unconfirmed here), long-break interval, auto start, strict mode, mini focus window details, focus notes, manual record, focus goal fields, estimated pomos/duration per task, timeline and distribution charts: unconfirmed.

## Countdown

### Takeaway
Countdown is an opt-in feature for birthdays, anniversaries and deadlines with recent additions for custom repeat, anniversary day-count mode and notes.

### Cited Findings
- Enable in mobile Settings > Tab Bar or desktop Settings > Features; mobile from v7.6.00, desktop from v6.3.00 (2025). — [AlternativeTo](https://alternativeto.net/news/2025/5/ticktick-adds-countdown-feature-to-track-important-events-and-deadlines)
- Later: anniversary day-calculation mode (whether first day counts), custom repeat rules (e.g. last day of month), per-countdown notes, custom colour in calendar. — [What's New](https://help.ticktick.com/articles/7082552170989486080)

### Inferences
- Holiday type, count up/down toggle, pinning, smart list display are plausible but unsourced.

### Gaps
- Types list, display styles, reminders, pinning, premium status.

## Notes, outline, Summary

### Takeaway
Notes live in Note-type lists, support Markdown, tags, attachments and conversion to/from tasks; Summary is a completed-task report inserted into a note.

### Cited Findings
- Note list created via Add List > Note List; notes cannot be completed, prioritised or assigned; can be tagged with attachments; templates (Meeting, Reading, Weekly Review) and user templates. — [Blog: notes 2020](https://blog.ticktick.com/2020/09/21/simplify-your-note-taking-ticktick/)
- Markdown supported; Convert to Task and task to note via "..." menu; note links can be pasted into tasks. — [Blog: notes 2020](https://blog.ticktick.com/2020/09/21/simplify-your-note-taking-ticktick/)
- Summary: filterable report of completed tasks (by list, tag etc.), inserted from a note ("Insert Task Summary" on desktop, not Mac in 2020), can be saved, printed, shared. — [Blog: notes 2020](https://blog.ticktick.com/2020/09/21/simplify-your-note-taking-ticktick/)
- Collapsible sections of long task content (Sep 15 release); audio attachment transcription with AI summary (Apr 29). — [What's New](https://help.ticktick.com/articles/7082552170989486080)
- Windows page mentions a daily wrap-up to review completed work and generate summaries. — [Windows page](https://ticktick.com/windows)
- Third-party CLIs export tasks/focus reports as json, csv, markdown (not a native feature). — [search summary](https://github.com/GeekMai90/ticktask)

### Gaps
- Outline view specifics, native export formats of Summary, how current Summary generator differs from 2020.

## Achievement score, statistics overview, completion curves, productive times

### Cited Findings
- Statistics track tasks, focus duration and habit logs for overall progress. — [Features page](https://ticktick.com/features)
- Profile data overview includes weekly habit status, task and focus statistics. — [Blog: habit 2020](https://blog.ticktick.com/2020/05/22/a-healthier-life-with-ticktick-habit/)

### Gaps
- Achievement score formula, levels, completion rate curve, most productive times: no source found.

## Windows desktop app

### Cited Findings
- Global quick capture Alt+Shift+A; desktop sticky notes pin tasks to screen; mini window can start Pomodoro; desktop widgets show and complete to-dos; task list and calendar side by side; daily wrap-up. — [Windows page](https://ticktick.com/windows)
- Page does not mention tray or lock. — [Windows page](https://ticktick.com/windows)
- Free plan caps: 9 lists, 99 tasks per list, 1 calendar (third-party); Premium price sources conflict (official page about US$49.99/yr vs $27.99-$35.99 elsewhere). — [Lark](https://www.larksuite.com/blog/ticktick-pricing); [Upgrade page](https://ticktick.com/upgrade)

### Gaps
- Widget types (list, calendar, matrix, focus), tray behaviour, lock, themes, start with Windows, command menu, full shortcut list, per-feature premium status: not confirmed.
