export const KATEX_VERSION = '0.16.47';

export function escapeHtml(input: string): string {
  return input
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function sanitizeExportFilename(title: string): string {
  const cleaned = title
    .replace(/\.md$/i, '')
    .replace(/[\\/:*?"<>|\x00-\x1f]/g, '_')
    .replace(/\.{2,}/g, '_')
    .trim();
  return cleaned || 'inkmd';
}

interface ExportThemeVars {
  bgBody: string;
  bgPanel: string;
  bgHover: string;
  borderColor: string;
  textPrimary: string;
  textSecondary: string;
  textMuted: string;
  headingColor: string;
  codeBg: string;
  codeText: string;
  preBg: string;
  preHeaderBg: string;
  preHeaderText: string;
  preText: string;
  accent: string;
  selection: string;
  markBg: string;
  markText: string;
  isDark: boolean;
}

function readActiveThemeVars(): ExportThemeVars {
  const fallbackLight: ExportThemeVars = {
    bgBody: '#ffffff',
    bgPanel: '#f8fafc',
    bgHover: '#f1f5f9',
    borderColor: '#cbd5e1',
    textPrimary: '#1e293b',
    textSecondary: '#475569',
    textMuted: '#526071',
    headingColor: '#0f172a',
    codeBg: '#f1f5f9',
    codeText: '#9a3412',
    preBg: '#f8fafc',
    preHeaderBg: '#eef2f6',
    preHeaderText: '#334155',
    preText: '#1e293b',
    accent: '#c2410c',
    selection: 'rgba(194, 65, 12, 0.14)',
    markBg: 'rgba(250, 204, 21, 0.42)',
    markText: '#0f172a',
    isDark: false,
  };

  if (typeof document === 'undefined' || typeof getComputedStyle !== 'function') {
    return fallbackLight;
  }

  const cs = getComputedStyle(document.documentElement);
  const v = (name: string, fb: string) => cs.getPropertyValue(name).trim() || fb;
  const isDark = document.documentElement.getAttribute('data-color-mode') === 'dark';

  return {
    bgBody: v('--bg-body', fallbackLight.bgBody),
    bgPanel: v('--bg-panel', fallbackLight.bgPanel),
    bgHover: v('--bg-hover', fallbackLight.bgHover),
    borderColor: v('--border-color', fallbackLight.borderColor),
    textPrimary: v('--text-primary', fallbackLight.textPrimary),
    textSecondary: v('--text-secondary', fallbackLight.textSecondary),
    textMuted: v('--text-muted', fallbackLight.textMuted),
    headingColor: v('--heading-color', fallbackLight.headingColor),
    codeBg: v('--code-bg', fallbackLight.codeBg),
    codeText: v('--code-text', fallbackLight.codeText),
    preBg: v('--pre-bg', fallbackLight.preBg),
    preHeaderBg: v('--pre-header-bg', fallbackLight.preHeaderBg),
    preHeaderText: v('--pre-header-text', fallbackLight.preHeaderText),
    preText: v('--pre-text', fallbackLight.preText),
    accent: v('--accent', fallbackLight.accent),
    selection: v('--selection', fallbackLight.selection),
    markBg: v('--mark-bg', fallbackLight.markBg),
    markText: v('--mark-text', fallbackLight.markText),
    isDark,
  };
}

export function buildExportHtmlDocument(title: string, bodyHtml: string): string {
  const safeTitle = sanitizeExportFilename(title);
  const escapedTitle = escapeHtml(safeTitle);
  const t = readActiveThemeVars();

  const hljsStyles = t.isDark
    ? `.hljs-comment,.hljs-quote{color:#8b949e;font-style:italic}.hljs-keyword,.hljs-doctag,.hljs-formula{color:#c678dd}.hljs-string,.hljs-regexp,.hljs-addition,.hljs-attribute{color:#98c379}.hljs-number,.hljs-attr,.hljs-variable,.hljs-type{color:#d19a66}.hljs-title,.hljs-section,.hljs-link,.hljs-meta{color:#61aeee}.hljs-built_in{color:#e6c07b}.hljs-literal{color:#56b6c2}`
    : `.hljs-comment,.hljs-quote{color:#5c6370;font-style:italic}.hljs-keyword,.hljs-doctag,.hljs-formula{color:#a626a4}.hljs-string,.hljs-regexp,.hljs-addition,.hljs-attribute{color:#2b7a30}.hljs-number,.hljs-attr,.hljs-variable,.hljs-type{color:#986801}.hljs-title,.hljs-section,.hljs-link,.hljs-meta{color:#2e67c2}.hljs-built_in{color:#8c5a00}.hljs-literal{color:#016984}`;

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapedTitle}</title>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@${KATEX_VERSION}/dist/katex.min.css" />
  <style>
    :root {
      --bg-body: ${t.bgBody};
      --bg-panel: ${t.bgPanel};
      --bg-hover: ${t.bgHover};
      --border-color: ${t.borderColor};
      --text-primary: ${t.textPrimary};
      --text-secondary: ${t.textSecondary};
      --text-muted: ${t.textMuted};
      --heading-color: ${t.headingColor};
      --code-bg: ${t.codeBg};
      --code-text: ${t.codeText};
      --pre-bg: ${t.preBg};
      --pre-header-bg: ${t.preHeaderBg};
      --pre-header-text: ${t.preHeaderText};
      --pre-text: ${t.preText};
      --accent: ${t.accent};
      --selection: ${t.selection};
      --mark-bg: ${t.markBg};
      --mark-text: ${t.markText};
    }
    body { font-family: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif; background: var(--bg-body); color: var(--text-primary); max-width: 760px; margin: 40px auto; padding: 0 24px; line-height: 1.75; }
    h1, h2, h3, h4, h5, h6 { color: var(--heading-color); margin-top: 1.5em; margin-bottom: 0.6em; line-height: 1.3; }
    h1 { border-bottom: 1px solid var(--border-color); padding-bottom: 0.3em; }
    h2 { border-bottom: 1px solid var(--border-color); padding-bottom: 0.2em; }
    h1 a, h2 a, h3 a, h4 a, h5 a, h6 a { color: inherit; }
    a { color: var(--accent); text-decoration: none; }
    a:hover { text-decoration: underline; }
    code { font-family: 'JetBrains Mono', ui-monospace, monospace; background: var(--code-bg); color: var(--code-text); padding: 0.18em 0.42em; border-radius: 4px; font-size: 0.875em; }
    pre { background: var(--pre-bg); border: 1px solid var(--border-color); padding: 1em; border-radius: 6px; overflow-x: auto; margin: 0; }
    pre code { background: transparent; padding: 0; color: var(--pre-text); display: block; }
    blockquote { border-left: 3px solid var(--accent); background: var(--selection); padding: 0.65em 1em; margin: 1.25em 0; color: var(--text-secondary); font-style: italic; border-radius: 0 6px 6px 0; }
    .frontmatter-card { border: 1px solid var(--border-color); background: var(--bg-panel); border-radius: 6px; padding: 0.75rem; margin-bottom: 1.5rem; font-family: monospace; font-size: 0.8em; }
    .callout { border-left: 4px solid var(--accent); background: var(--bg-panel); border-radius: 0 6px 6px 0; padding: 0.75rem 1rem; margin: 1.25rem 0; }
    .callout-note { border-color: #0ea5e9; background: rgba(14,165,233,0.1); }
    .callout-note .callout-title { color: #0284c7; }
    .callout-tip { border-color: #10b981; background: rgba(16,185,129,0.1); }
    .callout-tip .callout-title { color: #059669; }
    .callout-important { border-color: #a855f7; background: rgba(168,85,247,0.1); }
    .callout-important .callout-title { color: #9333ea; }
    .callout-warning { border-color: #f59e0b; background: rgba(245,158,11,0.1); }
    .callout-warning .callout-title { color: #d97706; }
    .callout-caution { border-color: #ef4444; background: rgba(239,68,68,0.1); }
    .callout-caution .callout-title { color: #dc2626; }
    .callout-title { display: flex; align-items: center; gap: 0.5rem; font-weight: 600; margin-bottom: 0.35rem; }
    table { width: 100%; border-collapse: collapse; margin: 1.25em 0; font-size: 0.925em; }
    th, td { border: 1px solid var(--border-color); padding: 0.65em 0.85em; }
    th { background: var(--bg-hover); color: var(--heading-color); }
    mark { background: var(--mark-bg); color: var(--mark-text); padding: 0.08em 0.25em; border-radius: 3px; }
    kbd { font-family: monospace; font-size: 0.82em; padding: 0.14em 0.42em; border: 1px solid var(--border-color); border-bottom-width: 2px; border-radius: 4px; background: var(--bg-panel); }
    details { margin: 1.1em 0; padding: 0.65em 0.9em; border: 1px solid var(--border-color); border-radius: 6px; }
    summary { cursor: pointer; font-weight: 600; color: var(--heading-color); }
    dt { font-weight: 700; color: var(--heading-color); margin-top: 0.8em; }
    dd { margin-left: 1.4em; padding-left: 0.8em; border-left: 2px solid var(--border-color); color: var(--text-secondary); }
    .footnotes { margin-top: 2.5rem; padding-top: 1rem; border-top: 1px solid var(--border-color); font-size: 0.875em; color: var(--text-secondary); }
    img { max-width: 100%; border-radius: 6px; border: 1px solid var(--border-color); }
    .katex-display { overflow-x: auto; padding: 0.5rem 0; }
    ${hljsStyles}
  </style>
</head>
<body>
${bodyHtml}
</body>
</html>`;
}

export function exportHtmlFile(title: string, previewElement: HTMLElement | null): void {
  const safeTitle = sanitizeExportFilename(title);
  const bodyHtml = previewElement?.innerHTML ?? '';
  const html = buildExportHtmlDocument(safeTitle, bodyHtml);

  const blob = new Blob([html], { type: 'text/html;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `${safeTitle}.html`;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
}

export async function copyHtmlToClipboard(previewElement: HTMLElement | null): Promise<void> {
  if (!previewElement) return;
  await navigator.clipboard.writeText(previewElement.innerHTML);
}
