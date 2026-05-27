# Longterm

Longterm is a small iOS app for turning long-term effort into work that can happen today.

The app looks like a fitness tracker because exercise is the easiest place to see the idea: choose a movement, choose an amount of work, spread it across the time you actually have, then do one small set when the moment arrives. But the design is not only for sports. The same model works for anything that improves through repeated, distributed effort: language practice, writing, music, rehab, reading, cleaning, studying, meditation, or any task where the hard part is not knowing what to do, but returning to it consistently.

## The Philosophy

Most productivity apps ask the user to plan too much and decide too often. That creates friction. The user opens the app and has to choose a project, choose a task, decide what matters, decide whether they have enough time, and then decide how much to do. That is too much negotiation for a normal day.

Longterm takes the opposite position:

- The user decides the setup once.
- The app divides the work into small boxes.
- The Wall shows only what is active now.
- The user taps into the active item and logs the current set.
- Past setups live on the Shelf so they can be restarted without rebuilding them.

The product is built around a simple belief: long-term progress should not require constant planning. It should become a visible, repeatable rhythm.

## Why This Works

Longterm works because it reduces the problem to the next small action.

Big goals are emotionally heavy. A goal like "100 push-ups", "study Chinese", or "write every day" can feel vague and easy to avoid. A box that says "3 reps at 4:30 PM" is concrete. It has a time, a size, and a clear finish.

The app uses a few behavioral principles:

1. **Tiny commitments beat vague ambition.** A small set is easier to start than a large session.
2. **Time windows remove decision fatigue.** The user chooses when reminders are allowed, and the app schedules work inside that real life boundary.
3. **The Wall creates focus.** Active work is visible. Archived or saved work is not competing for attention.
4. **The Shelf preserves memory.** A good setup can be reused without forcing the user to configure everything again.
5. **Progress is physical.** Boxes fill, move, grey out, and reorder. The user can feel the day advancing.
6. **Limits protect attention.** The app enforces a small number of active runs so the Wall stays useful.

This is why the app avoids becoming a database of todos. It is not asking "what could you do?" It is answering "what is the correct next piece of work?"

## Wall And Shelf

The app has two main places.

**The Wall** is for current active work. If something is on the Wall, it means the user is working on it now. The Wall stays simple because the user should not need to manage a project board during the day. Each active item shows the current row of scheduled boxes, and the item nearest to needing attention moves toward the top.

**The Shelf** is for saved setups and history. A setup on the Shelf is not active work. It is something the user has done before and may want to restart. The Shelf keeps the latest useful configuration: max, set size, duration, and total amount. Specific details belong inside the session history, not on the card.

That split matters. The Wall is for doing. The Shelf is for remembering.

## Not Just Sports

The core unit in Longterm is not really an exercise. It is a repeatable action.

Examples:

- Push-ups: 100 reps across one day.
- Language: 60 flashcards between 9 AM and 9 PM.
- Writing: 1,000 words across a morning.
- Music: 40 minutes of scales split into small sets.
- Cleaning: 12 small room tasks during a weekend.
- Reading: 80 pages over three days.
- Rehab: small prescribed movements inside safe reminder windows.

For exercise, the unit might be reps. For other work, the unit can be pages, minutes, cards, lines, problems, chores, or any countable piece. The important part is that the user can define a total amount, a time range, and a comfortable set size.

The time range is the user's real decision. A one-day setup is different from a seven-day setup because the user's available time and commitment are different. The app does not need heavy program types to understand that. The user's chosen range already describes the shape of the work.

## Design Principles

Longterm is intentionally quiet.

- No landing page inside the app.
- No big dashboard competing for attention.
- No complex program taxonomy unless the user truly needs it.
- No extra confirmation for the normal action.
- No visible undo banner after logging a set.
- No reminder windows are explicit, because silence is part of scheduling.

The interface should feel like paper: simple, direct, and durable. Buttons should be obvious. Active windows should be visually distinct. Completed boxes should feel finished. Reordering should be visible only when it helps the user understand what changed.

The user should be able to open the app, see the current work, and act without thinking about app mechanics.

## Current Product Model

The app currently supports:

- Creating a setup from a movement or repeated action.
- Choosing max, set size, duration, reminder window, and no-reminder windows.
- Placing active work on the Wall.
- Logging or skipping scheduled sets.
- Reordering Wall items by urgency.
- Saving previous setups on the Shelf.
- Restarting work from a saved setup.
- Editing active work while preserving completed boxes.
- Custom reminder sounds across multiple active items.
- A cap on active work so the Wall does not become noise.

## Development

This is a SwiftUI app using SwiftData.

Open the project:

```sh
open "Longterm Gym.xcodeproj"
```

Run tests:

```sh
xcodebuild test -project "Longterm Gym.xcodeproj" -scheme "Longterm Gym" -destination "platform=iOS Simulator,name=Longterm QA iPhone 17"
```

## The Longterm Idea

Longterm is for the kind of progress that does not happen in one heroic session.

It is for work that has to return tomorrow, and the day after, and the day after that. The app's job is to make that return feel simple: choose the shape once, put it on the Wall, and let the next box be enough.
