import { defineConfig } from "vite";

export default defineConfig({
  build: {
    lib: {
      entry: "src/main.js",
      name: "MoonLiteEditor",
      formats: ["iife"],
      fileName: () => "markdown-editor.js",
    },
    outDir: "../app/assets",
    emptyOutDir: false,
    minify: "esbuild",
    target: "es2020",
  },
});
