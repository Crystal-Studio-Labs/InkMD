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

export function exportHtmlFile(title: string, previewElement: HTMLElement | null): void {
  const bodyHtml = previewElement?.innerHTML ?? '';
  const safeTitle = sanitizeExportFilename(title);
  const escapedTitle = escapeHtml(safeTitle);

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapedTitle}</title>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.css" />
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, 'Inter', sans-serif; background: #121212; color: #d4d4d4; max-width: 820px; margin: 40px auto; padding: 0 24px; line-height: 1.7; }
    h1, h2, h3, h4 { color: #ffffff; margin-top: 1.5em; }
    h1 { border-bottom: 1px solid #333; padding-bottom: 0.3em; }
    a { color: #f97316; text-decoration: none; }
    code { font-family: monospace; background: #262626; padding: 0.2em 0.4em; border-radius: 4px; color: #fb923c; }
    pre { background: #0f0f0f; border: 1px solid #333; padding: 1em; border-radius: 6px; overflow-x: auto; }
    pre code { background: transparent; padding: 0; color: #e5e5e5; }
    blockquote { border-left: 3px solid #f97316; background: rgba(249,115,22,0.06); padding: 0.6em 1em; margin: 1.2em 0; }
    table { width: 100%; border-collapse: collapse; margin: 1.2em 0; }
    th, td { border: 1px solid #333; padding: 0.65em 0.85em; text-align: left; }
    th { background: #262626; color: #fff; }
  </style>
</head>
<body>
${bodyHtml}
</body>
</html>`;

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
