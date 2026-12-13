export const insertMarkdownSyntax = (
  textarea: HTMLTextAreaElement,
  prefix: string,
  suffix: string = '',
  placeholder: string = ''
) => {
  const start = textarea.selectionStart;
  const end = textarea.selectionEnd;
  const text = textarea.value;
  
  const selectedText = text.substring(start, end);
  const textToInsert = selectedText || placeholder;
  
  const newText = text.substring(0, start) + prefix + textToInsert + suffix + text.substring(end);
  
  const newSelectionStart = start + prefix.length;
  const newSelectionEnd = newSelectionStart + textToInsert.length;

  return {
    newText,
    newSelectionStart,
    newSelectionEnd
  };
};

export const downloadFile = (content: string, filename: string) => {
  const blob = new Blob([content], { type: 'text/markdown;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  
  const safeFilename = filename.endsWith('.md') ? filename : `${filename}.md`;
  link.download = safeFilename;
  
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
};

export const getWordCount = (text: string): number => {
  const trimmed = text.trim();
  if (!trimmed) return 0;
  return trimmed.split(/\s+/).length;
};

export const getCurrentDate = (): string => {
  return new Date().toLocaleDateString('en-CA'); // YYYY-MM-DD
};

export const getCurrentTime = (): string => {
  return new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
};

export const TABLE_TEMPLATE = `
| Header 1 | Header 2 |
| :--- | :--- |
| Cell 1 | Cell 2 |
| Cell 3 | Cell 4 |
`;