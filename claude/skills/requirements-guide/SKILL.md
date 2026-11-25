---
name: requirements-guide
description: Generate a requirements guide for a WebEOC change before it's built. It looks like a test guide, in violet, and describes per item the current issue, how to see it today and what's wanted instead. PJF refines it through the same feedback boxes. Once agreed it is frozen (read-only for good), and the stream's test guide later shows it behind a "Requirements" switch as the reference. Use at the start of every /delegate stream (regular and --auto), next to the repro flow for defects, or when PJF types /requirements-guide.
argument-hint: '[<stream / topic>]'
---

# /requirements-guide

A requirements guide is the **before** version of the test guide: the same screen-by-screen renders and
feedback boxes, with a violet colour scheme so it can't be mistaken for one. Each item describes the
current issue, how PJF can see it today, and what's wanted instead. It exists to agree the requirements
before planning, and later as the frozen reference while reviewing the test guide. Tool and flow format:
`~/code/webeoc-guide` (README; worked example `examples/agvic-branch-requirements.yaml`). Everything in the
**test-guide** skill about data (real dev records by default, Imperva limits), mocks, rendering and replying
with the link applies here too.

## When

- **/delegate streams, both modes**: right after reading the ticket, before investigating a fix (delegate
  skill, brief step 2). For defects the **repro flow stays as it is** (text flow, then wait for PJF); the
  requirements guide is its visual guide, linked in the same message. For other tasks, send a three-line
  requirements summary plus the link.
- **Ad hoc**: `/requirements-guide <topic>`.
- **Skip** (one line saying why) when the work isn't visual (list/group pushes, data scripts, server-side
  only): give the requirements as text.

## Content: one item per requirement

- **Flow file** `<stream>-requirements-guide.yaml` at the worktree root (outside a stream:
  `<topic>-requirements-guide.yaml`), with `kind: requirements` and `ticket:` set. It renders to
  `<stream>-requirements-guide.html`, git-excluded by `/*-guide.*`. That exact name is how the test guide
  finds it later.
- **One step per requirement** (acceptance criterion, reported defect, or behaviour wanted), in the ticket's
  numbering where it has one. Bundle variants (another position, another record state) into the same step,
  as in the test-guide skill's "Scope" section.
- Per step:
  - `context`: the current issue, in one line.
  - `instruction`: how to see it today.
  - `expect`: what happens now (shown as **Currently**).
  - `wanted`: what should happen instead (**Wanted**), in one or two lines.

  Shared context goes once on the scene (`before:` / `wanted:`).
- **Something new with nothing to show today** (a new view or field): show the closest current screen, and
  let `wanted` describe the addition.
- Take the current behaviour from the ticket, dev's records and the code. Never guess it. If you can't
  confirm it, say so in the step's `context` and ask.
- **Open questions** go in the flow's `intro`, numbered, so PJF can answer them in the General box.
- Render with `node ~/code/webeoc-guide/bin/webeoc-guide.js render <stream>-requirements-guide.yaml`. There is
  no `--uat` version.

## Refining

Until it's frozen, the guide is a working document:

- PJF's feedback reaches you like test guide feedback: use the **guide-feedback** skill (`webeoc-guide
  feedback` / `respond`, watch mode).
- Answer each item in the guide, update the flow file and re-render. Re-renders keep the feedback.
- When an answer changes a requirement, change that step's `wanted`, so the guide always says what's agreed.

## Freezing

Freeze at the **first** of these:

- the **Requirements agreed** button in the guide (a `[REQUIREMENTS AGREED]` item);
- PJF saying so in chat;
- PJF approving the plan (ExitPlanMode);
- **auto streams**: once the plan is written to scratch (`--by auto`).

Apply any feedback still waiting first, then run:

```
node ~/code/webeoc-guide/bin/webeoc-guide.js freeze <stream>-requirements-guide.html --by <PJF|auto>
```

After that:

- **Read-only for good.** The page stops taking input, the helper refuses saves, `render` refuses to
  overwrite the file, and freezing answers the agreed item. Never edit, re-render or move a frozen guide.
- **If a requirement changes later** (during testing, say), don't touch the frozen guide. Note the change in
  the test flow's `intro` and in the MR description, so the difference from the frozen reference is visible.
- Report `Requirements frozen.` in one line and continue with the pipeline. Mention any items still open.

## In the test guide

Nothing to do:

- A test flow in the same worktree finds `<stream>-requirements-guide.html` by its name and adds a
  **Requirements** switch next to the guide's title. The switch shows the frozen guide exactly as agreed, in
  dev and UAT guides; UAT readers don't see the dev notes or the discussion.
- Combined guides in the main checkout find each section's stream's guide in `.claude/worktrees/<stream>/`.
- `requirements: <file>` (or a list) in the test flow overrides this, and `requirements: false` turns it off.
- It doesn't change how the test guide is made: its steps, ticks and before/after toggle are the same.
- An unfrozen guide is embedded with a "not frozen" warning; `render` prints which file it embedded.
