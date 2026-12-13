import path from 'path';
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  server: {
    port: 3000,
    host: '0.0.0.0',
  },
  plugins: [react(), tailwindcss()],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './src'),
    },
  },
  build: {
    rollupOptions: {
      output: {
        manualChunks: {
          codemirror: [
            '@codemirror/state',
            '@codemirror/view',
            '@codemirror/commands',
            '@codemirror/language',
            '@codemirror/lang-markdown',
            '@codemirror/search',
            '@codemirror/autocomplete',
          ],
          markdown: [
            'react-markdown',
            'remark-gfm',
            'remark-math',
            'remark-frontmatter',
            'remark-gemoji',
            'rehype-highlight',
            'rehype-katex',
            'rehype-slug',
            'rehype-autolink-headings',
          ],
          katex: ['katex'],
        },
      },
    },
  },
});
