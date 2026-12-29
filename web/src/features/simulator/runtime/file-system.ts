export type FileChangeHandler = (
  path: string,
  data: string | null,
) => void;

export class VirtualFileSystem {
  private readonly files = new Map<string, string>();

  constructor(
    initialFiles: Record<string, string> = {},
    private readonly onChange: FileChangeHandler | null = null,
  ) {
    for (const [path, data] of Object.entries(initialFiles)) {
      this.files.set(path, data);
    }
  }

  read(path: string): string | undefined {
    return this.files.get(path);
  }

  write(path: string, data: string): boolean {
    this.files.set(path, data);
    this.onChange?.(path, data);
    return true;
  }

  remove(path: string): boolean {
    if (!this.files.delete(path)) {
      return false;
    }
    this.onChange?.(path, null);
    return true;
  }

  exists(path: string): boolean {
    return this.files.has(path);
  }

  list(path: string): string[] {
    const prefix = path.endsWith("/") ? path : `${path}/`;
    const entries = new Set<string>();
    for (const filePath of this.files.keys()) {
      if (!filePath.startsWith(prefix)) {
        continue;
      }
      const rest = filePath.slice(prefix.length);
      if (!rest) {
        continue;
      }
      entries.add(rest.split("/")[0]!);
    }
    return [...entries].sort((left, right) => left.localeCompare(right));
  }

  clearDirectory(path: string): string[] {
    const prefix = path.endsWith("/") ? path : `${path}/`;
    const removed: string[] = [];
    for (const filePath of [...this.files.keys()]) {
      if (filePath.startsWith(prefix)) {
        this.files.delete(filePath);
        removed.push(filePath);
      }
    }
    return removed;
  }

  entries(): Array<[string, string]> {
    return [...this.files.entries()];
  }
}
