// Stand-in for `vite build`: the UI's static files, into web (vite.config.ts build.outDir)
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";

const out = path.join(import.meta.dirname, "../shop_web/priv/static/ui");
mkdirSync(path.join(out, "assets"), { recursive: true });
writeFileSync(path.join(out, "index.html"), '<!doctype html><html><body><div id="root"></div><script src="/ui/assets/app.js"></script></body></html>\n');
writeFileSync(path.join(out, "assets/app.js"), 'document.getElementById("root").textContent = "Shop UI";\n');
