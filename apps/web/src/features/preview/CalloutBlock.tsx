import React from 'react';
import { Info, Lightbulb, AlertCircle, AlertTriangle, Flame } from 'lucide-react';
import type { CalloutKind } from './markdownExtensions';

const CALLOUT_CONFIG: Record<
  CalloutKind,
  { border: string; bg: string; titleColor: string; Icon: React.FC<{ size?: number }> }
> = {
  note: {
    border: 'border-sky-500',
    bg: 'bg-sky-500/8',
    titleColor: 'text-sky-400',
    Icon: Info,
  },
  tip: {
    border: 'border-emerald-500',
    bg: 'bg-emerald-500/8',
    titleColor: 'text-emerald-400',
    Icon: Lightbulb,
  },
  important: {
    border: 'border-purple-500',
    bg: 'bg-purple-500/8',
    titleColor: 'text-purple-400',
    Icon: AlertCircle,
  },
  warning: {
    border: 'border-orange-500',
    bg: 'bg-orange-500/10',
    titleColor: 'text-orange-400',
    Icon: AlertTriangle,
  },
  caution: {
    border: 'border-red-500',
    bg: 'bg-red-500/10',
    titleColor: 'text-red-400',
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
    <div className={`my-5 rounded-r-md border-l-4 ${cfg.border} ${cfg.bg} px-4 py-3`}>
      <div className={`flex items-center gap-2 font-semibold text-sm mb-1.5 ${cfg.titleColor}`}>
        <Icon size={16} />
        <span>{title}</span>
      </div>
      <div className="text-[var(--text-primary)] text-sm [&>p:last-child]:mb-0">{children}</div>
    </div>
  );
};
