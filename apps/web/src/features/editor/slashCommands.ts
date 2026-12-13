import type { CompletionContext, CompletionResult, Completion } from '@codemirror/autocomplete';
import { getCurrentDate, TABLE_TEMPLATE } from './markdownUtils';

export interface SlashCommandDef {
  label: string;
  detail: string;
  applyText: string;
}

export const SLASH_COMMANDS: SlashCommandDef[] = [
  {
    label: '/table',
    detail: 'Insert Markdown table',
    applyText: TABLE_TEMPLATE.trimStart(),
  },
  {
    label: '/mermaid',
    detail: 'Insert Mermaid flowchart',
    applyText: '```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```\n',
  },
  {
    label: '/math',
    detail: 'Insert KaTeX math block',
    applyText: '$$\nE = mc^2\n$$\n',
  },
  {
    label: '/note',
    detail: 'Insert Note callout',
    applyText: '> [!NOTE]\n> Key context here.\n',
  },
  {
    label: '/tip',
    detail: 'Insert Tip callout',
    applyText: '> [!TIP]\n> Helpful tip here.\n',
  },
  {
    label: '/warning',
    detail: 'Insert Warning callout',
    applyText: '> [!WARNING]\n> Important warning here.\n',
  },
  {
    label: '/code',
    detail: 'Insert TypeScript code block',
    applyText: '```typescript\n\n```\n',
  },
  {
    label: '/task',
    detail: 'Insert task checklist item',
    applyText: '- [ ] ',
  },
  {
    label: '/date',
    detail: 'Insert today’s ISO date',
    applyText: getCurrentDate(),
  },
  {
    label: '/hr',
    detail: 'Insert horizontal divider',
    applyText: '\n---\n',
  },
];

export function slashCommandCompletion(context: CompletionContext): CompletionResult | null {
  const match = context.matchBefore(/(?:^|\s)\/[a-zA-Z]*$/);
  if (!match) return null;

  const slashOffset = match.text.lastIndexOf('/');
  const from = match.from + slashOffset;

  const options: Completion[] = SLASH_COMMANDS.map((cmd) => ({
    label: cmd.label,
    detail: cmd.detail,
    type: 'keyword',
    apply: cmd.applyText,
  }));

  return {
    from,
    options,
    validFor: /^\/[a-zA-Z]*$/,
  };
}
