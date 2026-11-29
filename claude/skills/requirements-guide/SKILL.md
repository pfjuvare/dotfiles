---
name: requirements-guide
description: Generate a requirements guide for a WebEOC change before it's built. It looks like a test guide, in violet. For changes to something that exists, each item shows the current issue, how to see it today and what's wanted instead; for something new, text cards with why / wanted / done when, plus open questions and decisions to work out together. PJF refines it through the same feedback boxes. Once agreed it is frozen (read-only for good), and the stream's test guide later shows it behind a "Requirements" switch as the reference. Use at the start of every /delegate stream (regular and --auto), next to the repro flow for defects, or when PJF types /requirements-guide.
argument-hint: '[<stream / topic>]'
---

# /requirements-guide

A requirements guide is the **before** version of the test guide: the same renders and feedback boxes, with
a violet colour scheme so it can't be mistaken for one. It exists to agree the requirements with PJF before
planning, and later as the frozen reference while reviewing the test guide. Tool and flow format:
`~/code/webeoc-guide` (README; worked examples `examples/agvic-branch-requirements.yaml` for a change to an
existing view, `examples/agvic-new-feature-requirements.yaml` for something new). Everything in the
**test-guide** skill about data (real dev records by default, Imperva limits), mocks, rendering and replying
with the link applies here too.

## When

- **/delegate streams, both modes**: right after reading the ticket, before investigating a fix (delegate
  skill, brief step 2). For defects the **repro flow stays as it is** (text flow, then wait for PJF); the
  requirements guide is its visual guide, linked in the same message. For other tasks, send a three-line
  requirements summary plus the link.
- **Ad hoc**: `/requirements-guide <topic>`.
- **Skip** (one line saying why) only for tiny, unambiguous changes. Non-visual or brand-new work still
  gets a guide, as text cards.

## Content: one item per requirement

- **Flow file** `<stream>-requirements-guide.yaml` at the worktree root (outside a stream:
  `<topic>-requirements-guide.yaml`), with `kind: requirements` and `ticket:` set. It renders to
  `<stream>-requirements-guide.html`, git-excluded by `/*-guide.*`. That exact name is how the test guide
  finds it later.
- **One step per requirement** (acceptance criterion, reported defect, or behaviour wanted), in the ticket's
  numbering where it has one. Bundle variants (another position, another record state) into the same step,
  as in the test-guide skill's "Scope" section.
- **Changing something that exists** (a defect, or a change to a view): a scene with `view:`, rendered like a
  test guide. Per step:
  - `context`: the current issue, in one line (**Now**).
  - `instruction`: how to see it today.
  - `expect`: what happens now (**Currently**).
  - `wanted`: what should happen instead (**Wanted**), in one or two lines.

  Shared context goes once on the scene (`before:` / `wanted:`). Take the current behaviour from the ticket,
  dev's records and the code. Never guess it; if you can't confirm it, say so in `context` and ask.
- **Something new** (a new view, entity, workflow or field, or non-visual work): a scene **without** `view:`.
  Its steps are text cards, one per requirement:
  - `why`: the need behind it, one line;
  - `wanted`: the requirement itself;
  - `acceptance`: a short list, "done when" (**Done when**).

  If part of the work changes an existing screen, give that part its own scene with `view:`. One guide can mix both.
- **Working it out together** (flow level, mostly for new work):
  - `questions:` — each open question becomes its own card, so PJF answers it in place. Give each a `title`,
    an optional `why`, and `options` whenever there are a few obvious answers: they become answer buttons
    (`options: yesno` for a yes/no question, `multi: true` when several can apply). PJF clicks one, and the
    feedback box under it stays for "none of these". Phrase options as complete answers, so the pick needs
    no explanation.
  - `decisions:` — what's been settled (shown under **Scope**).
  - `outOfScope:` — what's deliberately excluded.

  When PJF answers a question, record the answer in `decisions` (and in any card it changes: `wanted` /
  `acceptance`) and re-render. **Keep the question card**: it shows the pick, and picking ticks it Agreed, so
  the frozen guide still shows what was asked and answered. Remove a question only if it turned out not to
  matter, saying so in its thread.
- **Referring to another item**: only by its item number in the guide, never "question 2" or "requirement 3".
  Write `{{item:<id>}}` (give that step or question an `id:`) or `{{item:<its exact title>}}`. The render turns
  it into "item 4", linked, numbered as the guide numbers it, and fails on a reference that matches nothing.
  E.g. "a tick, if the open question in {{item:q-verdict}} is agreed".
- **Agreed ticks**: each card's tick means "agreed"; picking an answer on a question ticks it. PJF can agree items one by one. Changing an agreed card's
  `wanted`, `acceptance`, `why` or `context` clears its tick and marks it re-test (re-agree), so nothing
  changes under an agreement unnoticed.
- Render with `node ~/code/webeoc-guide/bin/webeoc-guide.js render <stream>-requirements-guide.yaml`. There is
  no `--uat` version.

## Refining

Until it's frozen, the guide is a working document:

- PJF's feedback reaches you like test guide feedback: use the **guide-feedback** skill (`webeoc-guide
  feedback` / `respond`, watch mode).
- Answer each item in the guide, update the flow file and re-render. Re-renders keep the feedback.
- When an answer changes a requirement, change that step's `wanted` / `acceptance`, so the guide always says
  what's agreed. Settled questions are recorded in `decisions` (the question cards stay). Offer new cards for requirements that come up.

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
