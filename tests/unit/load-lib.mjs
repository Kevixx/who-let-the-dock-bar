import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
export const PLUGIN_ROOT = path.resolve(here, "../..");

export function loadLib(filename) {
  const fullPath = path.join(PLUGIN_ROOT, "lib", filename);
  const source = fs.readFileSync(fullPath, "utf8");
  const names = [...new Set(
    [...source.matchAll(/^(?:function|var)\s+([A-Za-z0-9_$]+)/gm)].map((m) => m[1])
  )];
  const factory = new Function(`${source}\nreturn { ${names.join(", ")} };`);
  return factory();
}
