---
title: Parity Extensions Fixture
author: Crystal Studio Labs
tags:
  - markdown
  - parity
  - v1.0.4
date: 2027-01-01
---

# Parity Extensions Fixture

## Callouts / Admonitions

> [!NOTE]
> Informational note with **bold**, *italic*, `code`, and a [link](https://ink-md.vercel.app/).

> [!TIP]
> Helpful tip with inline math $E = mc^2$.

> [!IMPORTANT]
> Crucial requirement before syncing offline vaults.

> [!WARNING]
> Double-check destructive actions before confirming.

> [!CAUTION]
> High-risk security notice.

## Footnotes

Here is a statement backed by a footnote[^1] and a second note[^ref-two].

[^1]: First footnote body explaining local-first persistence.
[^ref-two]: Second footnote with **emphasis** and `SHA-256`.

## Mermaid Diagrams

```mermaid
flowchart LR
    A[Edit Note] --> B{Auto-Save?}
    B -->|Yes| C[Write .md]
    B -->|No| D[Wait Ctrl+S]
    C --> E[Sync Drive]
```

```mermaid
sequenceDiagram
    participant U as User
    participant App as InkMD
    participant GD as Google Drive
    U->>App: Save note
    App->>GD: Upload delta
    GD-->>App: 200 OK
```

## Inline Extended Syntax

- Superscript: E = mc^2^
- Subscript: Water is H~2~O
- Highlight: This phrase is ==highlighted text== in a sentence.
- Emoji shortcodes: :rocket: :sparkles: :white_check_mark:
- WikiLinks: See [[Welcome Guide]] and [[Roadmap|Project Roadmap]].

## Definition List

InkMD
: Local-first Markdown workspace built by Crystal Studio Labs.

## Safe Inline HTML

Press <kbd>Ctrl</kbd>+<kbd>S</kbd> to save.<br>
Here is <mark>marked HTML</mark>, <u>underlined</u>, H<sub>2</sub>O, and x<sup>2</sup>.

<details>
<summary>Expand details block</summary>

Inside the collapsible details section with `inline code`.

</details>

<table>
  <thead>
    <tr><th>Format</th><th>Status</th></tr>
  </thead>
  <tbody>
    <tr><td>GFM</td><td>Supported</td></tr>
    <tr><td>HTML Table</td><td>Safe Subset</td></tr>
  </tbody>
</table>
