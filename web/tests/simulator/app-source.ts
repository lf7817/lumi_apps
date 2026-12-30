import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const projectRoot = fileURLToPath(new URL("../..", import.meta.url));
const repoRoot = path.resolve(projectRoot, "..");

export interface AppSourceBundle {
  main: string;
  files: Record<string, string>;
  initialFiles: Record<string, string>;
}

export function loadAppSource(appId: string): AppSourceBundle {
  const sourceRoot = path.join(repoRoot, "apps", appId, "src");
  const files: Record<string, string> = {};
  const initialFiles: Record<string, string> = {};

  function walk(directory: string, relativeParts: string[]): void {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      if (entry.name.startsWith(".")) {
        continue;
      }
      const filePath = path.join(directory, entry.name);
      const parts = [...relativeParts, entry.name];
      if (entry.isDirectory()) {
        walk(filePath, parts);
      } else if (entry.isFile() && entry.name.endsWith(".lua")) {
        const relativePath = parts.join("/");
        const data = readFileSync(filePath, "utf8");
        files[relativePath] = data;
        initialFiles[`/apps/${appId}/payload/${relativePath}`] = data;
      }
    }
  }

  walk(sourceRoot, []);
  return {
    main: files["main.lua"] ?? "",
    files,
    initialFiles,
  };
}
