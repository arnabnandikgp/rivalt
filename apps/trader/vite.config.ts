import { defineConfig } from "vite";

export default defineConfig(({ command }) => ({
  define: {
    "process.env": JSON.stringify({
      NODE_ENV: command === "build" ? "production" : "development",
    }),
  },
  server: {
    host: "127.0.0.1",
    fs: {
      deny: [
        ".env",
        ".env.*",
        "*.{crt,pem}",
        "**/.git/**",
        "**/.local/**",
        "**/.tools/**",
      ],
    },
    proxy: {
      "/demo": {
        target: "http://127.0.0.1:18124",
        changeOrigin: true,
        rewrite: (path) => path.replace(/^\/demo/, ""),
      },
    },
  },
  build: { target: "es2022" },
}));
