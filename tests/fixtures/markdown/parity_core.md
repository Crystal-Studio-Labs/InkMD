# Parity Core Fixture

## Headings

### Level 3 Heading
#### Level 4 Heading
##### Level 5 Heading
###### Level 6 Heading

## Emphasis & Inline Formatting

This paragraph includes **bold text**, *italic text*, ***bold italic***, ~~strikethrough~~, `inline code`, and an escaped literal \*asterisk\* plus \$5 and \$10 currency amounts.

Special HTML entities: &amp; &lt; &gt; &quot; &#169; — and Unicode: café, naïve, 日本語, বাংলা, ଓଡ଼ିଆ.

## Links & Images

- Safe HTTPS link: [InkMD Web](https://ink-md.vercel.app/)
- Relative anchor link: [Jump to Tables](#tables)
- Image syntax: ![InkMD Emblem](https://ink-md.vercel.app/favicon.svg)

## Tables

| Feature | Alignment Left | Centered | Right |
| :--- | :--- | :---: | ---: |
| CommonMark | Basic | Yes | 100 |
| GFM Tables | Extended | Yes | 250 |
| Escaped Pipe | `a \| b` | OK | 42 |

## Nested Mixed Lists & Tasks

1. First ordered item
   - Nested bullet item
   - Another nested bullet
     - [x] Completed nested task
     - [ ] Pending nested task
2. Second ordered item
   1. Sub-item A
   2. Sub-item B

- [x] Root completed task
- [ ] Root pending task

## Nested Blockquotes

> Outer quote level 1 with **bold**.
>
> > Nested quote level 2 with `code`.
> >
> > - [ ] Task inside blockquote
> >
> > > Deep quote level 3.

---

## Code Fences

```typescript
interface NoteMeta {
  id: string;
  title: string;
  updatedAt: number;
}

export function formatTitle(meta: NoteMeta): string {
  return `${meta.title} (${meta.id})`;
}
```

```python
def fibonacci(n: int) -> list[int]:
    seq = [0, 1]
    for _ in range(max(0, n - 2)):
        seq.append(seq[-1] + seq[-2])
    return seq[:n]
```

```
Plain single-line code fence without language
```

````markdown
```js
console.log("four-backtick outer fence");
```
````
