import React, { useEffect, useId, useState } from 'react';
import { Copy, Check, Download } from 'lucide-react';

let mermaidInitialized = false;
const svgCache = new Map<string, string>();

interface MermaidBlockProps {
  chart: string;
}

export const MermaidBlock: React.FC<MermaidBlockProps> = React.memo(({ chart }) => {
  const trimmed = chart.trim();
  const id = useId().replace(/:/g, '');
  const [svg, setSvg] = useState<string>(() => svgCache.get(trimmed) ?? '');
  const [error, setError] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const cached = svgCache.get(trimmed);
    if (cached) {
      setSvg(cached);
      setError(null);
      return;
    }

    let cancelled = false;
    const renderChart = async () => {
      try {
        const { default: mermaid } = await import('mermaid');
        if (!mermaidInitialized) {
          mermaid.initialize({
            startOnLoad: false,
            theme: 'dark',
            themeVariables: {
              primaryColor: '#262626',
              primaryBorderColor: '#f97316',
              primaryTextColor: '#e5e5e5',
              lineColor: '#a3a3a3',
              background: '#121212',
            },
            securityLevel: 'strict',
          });
          mermaidInitialized = true;
        }
        const { svg: renderedSvg } = await mermaid.render(`mermaid-${id}`, trimmed);
        svgCache.set(trimmed, renderedSvg);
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
  }, [trimmed, id]);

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
      <div className="my-4 rounded-md border border-red-500/40 bg-red-950/30 p-3 text-xs text-red-300 font-mono">
        Mermaid error: {error}
      </div>
    );
  }

  return (
    <div className="my-5 rounded-md border border-[#333333] bg-[#0f0f0f] overflow-hidden">
      <div className="flex items-center justify-between px-3 py-1.5 bg-[#1a1a1a] border-b border-[#333333] text-[11px] font-mono text-[#a3a3a3]">
        <span>mermaid</span>
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={handleCopySvg}
            className="flex items-center gap-1 px-2 py-0.5 rounded hover:bg-[#262626] hover:text-white transition-colors"
            title="Copy SVG"
          >
            {copied ? <Check size={12} className="text-orange-500" /> : <Copy size={12} />}
            <span>{copied ? 'Copied' : 'Copy SVG'}</span>
          </button>
          <button
            type="button"
            onClick={handleDownloadSvg}
            className="flex items-center gap-1 px-2 py-0.5 rounded hover:bg-[#262626] hover:text-white transition-colors"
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
