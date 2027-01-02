---
unclosed: [true, false
broken: : : yaml
---

# Edge & Fuzz Fixture

## XSS Link & HTML Neutralization

- Bad JS link: [click me](javascript:alert(1))
- Bad data HTML link: [payload](data:text/html,<script>alert(1)</script>)
- Raw script tag: <script>window.__xss = true;</script>
- Inline event handler: <img src="x" onerror="alert(1)" alt="bad" />

## Deeply Nested Blockquotes (10 levels)

> L1
> > L2
> > > L3
> > > > L4
> > > > > L5
> > > > > > L6
> > > > > > > L7
> > > > > > > > L8
> > > > > > > > > L9
> > > > > > > > > > L10

## RTL / Bidi & ZWJ Emoji

مرحبا بالعالم — English mixed with العربية and שלום עולם.

Family ZWJ emoji: 👨‍👩‍👧‍👦 and technologist: 👩‍💻 and flags: 🇮🇳 🇯🇵.

## Wide 20-Column Table

| C1 | C2 | C3 | C4 | C5 | C6 | C7 | C8 | C9 | C10 | C11 | C12 | C13 | C14 | C15 | C16 | C17 | C18 | C19 | C20 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |

## Unclosed Display Math

$$
\frac{1}{x} + \sqrt{y}

## Unclosed Code Fence

```rust
fn main() {
    println!("unclosed fence");
}
