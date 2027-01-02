import React from 'react';
import { Info, Lightbulb, AlertCircle, AlertTriangle, Flame } from 'lucide-react';
import type { CalloutKind } from './markdownExtensions';

const CALLOUT_CONFIG: Record<
  CalloutKind,
  { border: string; bg: string; titleColor: string; Icon: React.FC<{ size?: number }> }
> = {
  note: {
    border: 'border-sky-500',
    bg: 'bg-sky-500/10',
    titleColor: 'text-sky-600',
    Icon: Info,
  },
  tip: {
    border: 'border-emerald-500',
    bg: 'bg-emerald-500/10',
    titleColor: 'text-emerald-600',
    Icon: Lightbulb,
  },
  important: {
    border: 'border-purple-500',
    bg: 'bg-purple-500/10',
    titleColor: 'text-purple-600',
    Icon: AlertCircle,
  },
  warning: {
    border: 'border-amber-500',
    bg: 'bg-amber-500/10',
    titleColor: 'text-amber-600',
    Icon: AlertTriangle,
  },
  caution: {
    border: 'border-red-500',
    bg: 'bg-red-500/10',
    titleColor: 'text-red-500',
    Icon: Flame,
  },
};

interface CalloutBlockProps {
  kind: CalloutKind;
  title: string;
  children: React.ReactNode;
}

export const CalloutBlock: React.FC<CalloutBlockProps> = ({ kind, title, children }) => {
  const cfg = CALLOUT_CONFIG[kind];
  const Icon = cfg.Icon;

  return (
    <div
      data-callout={kind}
      className={`callout callout-${kind} my-5 rounded-r-md border-l-4 ${cfg.border} ${cfg.bg} px-4 py-3`}
    >
      <div className={`callout-title flex items-center gap-2 font-semibold text-sm mb-1.5 ${cfg.titleColor}`}>
        <Icon size={16} />
        <span>{title}</span>
      </div>
      <div className="callout-body text-[var(--text-primary)] text-sm [&>p:last-child]:mb-0">
        {children}
      </div>
    </div>
  );
};
