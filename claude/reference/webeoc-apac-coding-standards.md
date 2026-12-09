---
paths:
    - 'board-inputs/**/*.xhtml'
    - 'board-displays/**/*.xhtml'
    - 'board-resources/**/*.js'
    - 'board-resources/**/*.css'
description: APAC team coding standards and code-review checklist for WebEOC boards (HTML/XML views, input views, display views, JavaScript). The team-agreed baseline; other WebEOC rule files go into more detail.
---

# WebEOC - APAC Coding Standards & Best Practices

Converted from the team's `coding-standards-template.docx`. Where the board you're working on already does something differently, follow the board: **be consistent**.

## 1. HTML/XML

### 1.1 General

- **Be consistent!**
- **Naming:** DOM elements like IDs and field names use `snake_case`. If the existing board uses a different naming convention, follow that.
- **Structure:** Inline JS is preferred, unless it makes sense to move it to a board resource (reuse across multiple views, or the JS is complex/long).
- **Accessibility:** Meet the appropriate accessibility standards. At minimum, colour contrast must meet W3C standards and elements must have `aria-label`s for screen readers.
- **Comments:** Comment your code unless it's clearly unnecessary. Err on the side of over-explaining rather than under.
- **Table and view IDs:** Exhaust every option before hardcoding table IDs. View IDs are still needed for BoardScript; if you have to hardcode one, do it sensibly, with a reference file covering all environments.
- **`SELECT FROM` expressions:** Last resort only. They need approval to enable on a client's system if not already enabled.
- **Disabling escaping on fields:** Don't. HTML can be injected and the browser will run it.
- **Textarea:** Add the `format="html"` attribute.

### 1.2 Input views

- **Naming and IDs:** Be consistent with the board; otherwise `snake_case`.
- **Validation:** Use the APAC standard for validation, or follow what's already on the board.
- **Defaults and placeholders:** Follow the existing board standard, or the APAC standard for new builds.
- **Field types:** Date or datetime fields must explicitly use `fieldtype="datetime"`.
- **Viewlinks on input views:** No `<viewlink>`s in an input view unless they are visible/clickable or you're using `BoardScript.OpenView` (or a variant).

### 1.3 Display views

- **`eocrepeatallrecords`:** `rowcount` greater than 100, or `0`, only for specific use cases. Otherwise it risks performance issues.
- **Filtering with JS:** Generally a bad approach; the design should be reviewed. There are exceptions.
- **Per-record API calls:** Making an API call per record on a list view is generally a bad idea and causes performance issues.
- **`updatesection`:** Put them in the correct place and make sure they exist on display views. Never nest an `updatesection` inside another one (a `<script>` in the inner one runs twice). Every `updatesection` element must have an `id`.
- **`disableclick="true"`:** Always, unless you want the go-to-input-on-click behaviour.

## 2. JavaScript

- **Formatting and style:** Be consistent. Double quotes (`""`) preferred, but consistency matters more.
- **Variables:** `let`/`const` and function names in `camelCase`; global variables in `UPPERCASE`. Descriptive names that aren't too long.
- **`var`:** Don't use it. Replace with `let`/`const` when you come across it.
- **ViewBase:** Use ViewBase where you can.
- **API calls:** Use the API library. If you can't, structure calls following an APAC `api-reference.js` file. Don't hand-roll your own; be consistent with what already exists.
- **`setTimeout`:** Don't use it to wait for something to finish. Legitimate uses (e.g. pushing work to the end of the execution queue) are rare.
- **`sessionStorage`/`localStorage`:** Generally unnecessary. To pass values between views, use view parameters. Use storage only with caution, for genuine cases.
- **BoardScript:** Don't use BoardScript for data operations. Use the API instead.

## 3. Review checklist

Use as a guide for what to look for in a code review.

- Is the code understandable? Can you reason out what it's trying to do? Good test: if you had to fix it at 2 a.m., would you be OK with how it's written?
- Is it obviously inefficient, or does it have performance issues?
- Is it consistent with the existing code?
- If you're unsure why something was built a certain way, ask on the merge request.
- Does `eocrepeatallrecords` have a specific `rowcount`? Is it `0`? Greater than 100?
- Is something written in JS that could be done with WebEOC tags / native functionality?
- Are the datetime fields `datetime`s?
- Are variables and functions named logically?
