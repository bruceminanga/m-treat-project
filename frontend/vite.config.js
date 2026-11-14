// frontend/vite.config.js
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import path from 'path'

const isStandalone = process.env.VITE_STANDALONE === 'true'

export default defineConfig({
  plugins: [react()],
  build: isStandalone
    ? {
      outDir: 'dist',
      emptyOutDir: true,
    }
    : {
      outDir: path.resolve(__dirname, '../static/dist'),
      emptyOutDir: true,
      assetsDir: '',
      manifest: true,
      rollupOptions: {
        input: path.resolve(__dirname, 'src/main.jsx'),
        output: {
          entryFileNames: 'main.js',
          chunkFileNames: '[name].[hash].js',
          assetFileNames: (assetInfo) => {
            if (assetInfo.name.endsWith('.css')) {
              return 'main.css';
            }
            return '[name].[ext]';
          }
        }
      }
    },
  server: {
    host: '0.0.0.0',
    port: 5173,
    strictPort: true,
    watch: {
      usePolling: true,
    },
    proxy: {
      '/api': {
        target: process.env.VITE_BACKEND_URL || 'http://backend:8000',
        changeOrigin: true,
      },
    }
  }
})