// Stand-in for `build:ssr`: the dist-ssr layout server.js serves
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";

const out = path.join(import.meta.dirname, "dist-ssr");
mkdirSync(path.join(out, "client/assets"), { recursive: true });
mkdirSync(path.join(out, "server"), { recursive: true });
writeFileSync(path.join(out, "ssr.json"), JSON.stringify({ base: "/ui/", outlet: "<!--ssr-outlet-->" }));
writeFileSync(path.join(out, "client/index.html"), '<!doctype html><html><body><div id="root"><!--ssr-outlet--></div><script src="/ui/assets/app.js"></script></body></html>\n');
writeFileSync(path.join(out, "client/assets/app.js"), "// hydrates the server-rendered page\n");
writeFileSync(path.join(out, "server/entry-server.js"), 'export const render = () => "<h1>Shop UI, rendered on the server</h1>";\n');
