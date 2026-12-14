import { describe, it, expect } from 'vitest';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MarkdownPreview } from '../src/features/preview/MarkdownPreview';

const STRESS_MARKDOWN = `# Advanced Markdown & LaTeX Rendering Test

> A comprehensive stress test for modern Markdown editors and renderers.

## 1. Typography

# Heading 1
## Heading 2
### Heading 3
#### Heading 4
##### Heading 5
###### Heading 6

**Bold text** | *Italic text* | ***Bold italic*** | ~~Strikethrough~~ | \`Inline code\`

A paragraph with a [hyperlink](https://example.com), an escaped character \\* and a footnote reference[^1].

[^1]: This is a footnote.

---

## 2. Mathematics — Inline

Euler's identity: $e^{i\\pi}+1=0$

Quadratic formula: $x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}$

Limit: $\\lim_{x\\to\\infty}\\left(1+\\frac{1}{x}\\right)^x=e$

## 3. Mathematics — Display

### Calculus

$$
\\int_{0}^{\\infty} e^{-x^2}\\,dx=\\frac{\\sqrt{\\pi}}{2}
$$

$$
\\frac{d}{dx}\\left(x^n\\right)=nx^{n-1}
$$

### Summation

$$
\\sum_{k=1}^{n} k = \\frac{n(n+1)}{2}
$$

### Matrix

$$
A=
\\begin{bmatrix}
1 & 2 & 3 \\\\
4 & 5 & 6 \\\\
7 & 8 & 9
\\end{bmatrix}
$$

### Piecewise Function

$$
f(x)=
\\begin{cases}
x^2 & x\\geq 0 \\\\
-x & x<0
\\end{cases}
$$

### Multiline Equations

$$
\\begin{aligned}
(a+b)^2 &= (a+b)(a+b) \\\\
&=a^2+ab+ba+b^2 \\\\
&=a^2+2ab+b^2
\\end{aligned}
$$

### Probability

$$
P(A\\mid B)=\\frac{P(B\\mid A)P(A)}{P(B)}
$$

### Maxwell's Equations

$$
\\begin{aligned}
\\nabla\\cdot\\mathbf{E}&=\\frac{\\rho}{\\varepsilon_0}\\\\
\\nabla\\cdot\\mathbf{B}&=0\\\\
\\nabla\\times\\mathbf{E}&=-\\frac{\\partial\\mathbf{B}}{\\partial t}\\\\
\\nabla\\times\\mathbf{B}&=\\mu_0\\mathbf{J}+\\mu_0\\varepsilon_0\\frac{\\partial\\mathbf{E}}{\\partial t}
\\end{aligned}
$$

## 4. Nested Lists

1. Mathematics
   - Algebra
     - Linear algebra
     - Abstract algebra
   - Calculus
2. Computer Science
   - Algorithms
   - Data structures
     1. Arrays
     2. Linked lists
     3. Trees

- [x] Markdown parsing
- [x] Inline LaTeX
- [ ] Display LaTeX
- [ ] Code highlighting

## 5. Tables

| Algorithm | Time Complexity | Space Complexity |
|:---|:---:|---:|
| Binary Search | $O(\\log n)$ | $O(1)$ |
| Merge Sort | $O(n\\log n)$ | $O(n)$ |
| Quick Sort | $O(n^2)$ worst | $O(\\log n)$ |
| BFS | $O(V+E)$ | $O(V)$ |
| Dijkstra | $O((V+E)\\log V)$ | $O(V)$ |

## 6. Code Blocks

### Python

\`\`\`python
from math import factorial

def binomial(n: int, k: int) -> int:
    return factorial(n) // (
        factorial(k) * factorial(n - k)
    )

print(binomial(10, 3))  # 120
\`\`\`

### JavaScript

\`\`\`javascript
const fibonacci = (n) => {
  if (n <= 1) return n;
  return fibonacci(n - 1) + fibonacci(n - 2);
};

console.log(fibonacci(10));
\`\`\`

### C++

\`\`\`cpp
#include <iostream>
#include <vector>
using namespace std;

int main() {
    vector<int> values = {1, 2, 3, 4, 5};

    for (const auto& value : values) {
        cout << value << " ";
    }
    return 0;
}
\`\`\`

### JSON

\`\`\`json
{
  "name": "Markdown Test",
  "version": "1.0.0",
  "features": ["latex", "tables", "code"],
  "enabled": true
}
\`\`\`

### Bash

\`\`\`bash
#!/bin/bash
for file in *.md; do
    echo "Processing: $file"
done
\`\`\`

## 7. Blockquotes

> Markdown is a lightweight markup language.
>
> > Nested blockquote.
> >
> > > Third-level nesting.

## 8. Horizontal Rules

---

***

___

## 9. Special Characters & Edge Cases

HTML entities: &amp; &lt; &gt; &copy; &trade; &nbsp;

Escaped Markdown: \\*not italic\\*, \\# not a heading.

Unicode: ∑ ∫ ∂ ∇ ∞ ≈ ≠ ≤ ≥ ± √ π α β γ Δ Ω

Superscript: x^2^ (extension-dependent)

Subscript: H~2~O (extension-dependent)

## 10. Long Mathematical Expression

$$
\\mathcal{L}(\\theta)=
-\\frac{1}{N}\\sum_{i=1}^{N}
\\left[
y_i\\log(\\hat{y}_i)
+(1-y_i)\\log(1-\\hat{y}_i)
\\right]
+\\lambda\\|\\theta\\|_2^2
$$

## 11. Final Rendering Challenge

$$
\\boxed{
E=mc^2
}
$$

**End of test.** If everything renders correctly, your Markdown engine passes a solid baseline stress test.
`;

describe('Stress Markdown & LaTeX rendering', () => {
  it('renders headings h1-h6, footnotes, katex math, tables, code blocks, sub/sup without raw katex errors', () => {
    const html = renderToStaticMarkup(
      <MarkdownPreview
        markdown={STRESS_MARKDOWN}
        previewRef={{ current: null }}
        onScroll={() => {}}
        onUpdateMarkdown={() => {}}
      />
    );
    expect(html).toContain('<h1');
    expect(html).toContain('<h6');
    expect(html).toContain('katex');
    expect(html).toContain('footnotes');
    expect(html).not.toContain('katex-error');
    expect(html).toContain('<sup>2</sup>');
    expect(html).toContain('<sub>2</sub>');
  });
});
