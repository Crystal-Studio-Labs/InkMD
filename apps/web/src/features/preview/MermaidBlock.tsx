import React, { useEffect, useId, useState } from 'react';
import { Copy, Check, Download } from 'lucide-react';
import { isDarkTheme, resolveTheme } from '../../core/theme';

let mermaidLastDark: boolean | null = null;
const svgCache = new Map<string, string>();

interface MermaidBlockProps {
  chart: string;
}

export const MermaidBlock: React.FC<MermaidBlockProps> = React.memo(({ chart }) => {
  const trimmed = chart.trim();
  const id = useId().replace(/:/g, '');
  const isDark =
    typeof document !== 'undefined' &&
    isDarkTheme(resolveTheme(document.documentElement.getAttribute('data-theme')));
  const cacheKey = `${isDark ? 'dark' : 'light'}:${trimmed}`;

  const [svg, setSvg] = useState<string>(() => svgCache.get(cacheKey) ?? '');
  const [error, setError] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const cached = svgCache.get(cacheKey);
    if (cached) {
      setSvg(cached);
      setError(null);
      return;
    }

    let cancelled = false;
    const renderChart = async () => {
      try {
        const { default: mermaid } = await import('mermaid');
        if (mermaidLastDark !== isDark) {
          mermaid.initialize({
            startOnLoad: false,
            theme: isDark ? 'dark' : 'default',
            securityLevel: 'strict',
          });
          mermaidLastDark = isDark;
        }
        const { svg: renderedSvg } = await mermaid.render(`mermaid-${id}-${isDark ? 'd' : 'l'}`, trimmed);
        svgCache.set(cacheKey, renderedSvg);
        if (!cancelled) {
          setSvg(renderedSvg);
          setError(null);
        }
      } catch (err) {
        if (!cancelled) {
          setError(err instanceof Error ? err.message : 'Invalid Mermaid syntax');
        }
      }
    };
    renderChart();
    return () => {
      cancelled = true;
    };
  }, [trimmed, id, isDark, cacheKey]);

  const handleCopySvg = async () => {
    if (!svg) return;
    await navigator.clipboard.writeText(svg);
    setCopied(true);
    setTimeout(() => setCopied(false), 1800);
  };

  const handleDownloadSvg = () => {
    if (!svg) return;
    const blob = new Blob([svg], { type: 'image/svg+xml;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `diagram-${id}.svg`;
    link.click();
    URL.revokeObjectURL(url);
  };

  if (error) {
    return (
      <div className="my-4 rounded-md border border-red-500/40 bg-red-500/10 p-3 text-xs text-red-500 font-mono">
        Mermaid error: {error}
      </div>
    );
  }

  return (
    <div className="my-5 rounded-md border border-[var(--border-color)] bg-[var(--bg-body)] overflow-hidden">
      <div className="flex items-center justify-between px-3 py-1.5 bg-[var(--bg-panel)] border-b border-[var(--border-color)] text-[11px] font-mono text-[var(--text-secondary)]">
        <span>mermaid</span>
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={handleCopySvg}
            className="flex items-center gap-1 px-2 py-0.5 rounded hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)] transition-colors"
            title="Copy SVG"
          >
            {copied ? <Check size={12} className="text-[var(--accent)]" /> : <Copy size={12} />}
            <span>{copied ? 'Copied' : 'Copy SVG'}</span>
          </button>
          <button
            type="button"
            onClick={handleDownloadSvg}
            className="flex items-center gap-1 px-2 py-0.5 rounded hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)] transition-colors"
            title="Download SVG"
          >
            <Download size={12} />
            <span>SVG</span>
          </button>
        </div>
      </div>
      <div
        className="flex justify-center overflow-x-auto p-4 min-h-[72px]"
        dangerouslySetInnerHTML={{ __html: svg }}
      />
    </div>
  );
});

MermaidBlock.displayName = 'MermaidBlock';
