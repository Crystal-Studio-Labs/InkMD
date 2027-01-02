import React, { useState } from 'react';
import { Copy, Check } from 'lucide-react';

interface CodeBlockProps {
  language?: string;
  rawCode: string;
  children: React.ReactNode;
}

export const CodeBlock: React.FC<CodeBlockProps> = ({ language, rawCode, children }) => {
  const [copied, setCopied] = useState(false);

  const handleCopy = async () => {
    await navigator.clipboard.writeText(rawCode);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1800);
  };

  return (
    <div className="my-5 rounded-md border border-[var(--border-color)] bg-[var(--pre-bg)] overflow-hidden">
      <div className="flex items-center justify-between px-3 py-1.5 bg-[var(--pre-header-bg)] border-b border-[var(--border-color)] text-[11px] font-mono text-[var(--pre-header-text)]">
        <span className="uppercase tracking-wider">{language || 'code'}</span>
        <button
          type="button"
          onClick={handleCopy}
          className="flex items-center gap-1 px-2 py-0.5 rounded hover:bg-[var(--bg-hover)] hover:text-[var(--heading-color)] transition-colors"
          title="Copy code"
        >
          {copied ? <Check size={12} className="text-[var(--accent)]" /> : <Copy size={12} />}
          <span>{copied ? 'Copied' : 'Copy'}</span>
        </button>
      </div>
      <pre className="!border-0 !rounded-none !m-0">{children}</pre>
    </div>
  );
};
