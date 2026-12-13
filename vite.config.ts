import path from 'path';
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, '.', '');
  return {
    server: {
      port: 3000,
      host: '0.0.0.0',
    },
    plugins: [react(), tailwindcss()],
    define: {
      'process.env.API_KEY': JSON.stringify(env.GEMINI_API_KEY),
      'process.env.GEMINI_API_KEY': JSON.stringify(env.GEMINI_API_KEY),
    },
    resolve: {
      alias: {
        '@': path.resolve(__dirname, '.'),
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
  };
});
