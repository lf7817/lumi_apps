const DB_NAME = "lumi-simulator-files";
const DB_VERSION = 1;
const STORE_NAME = "files";
const MAX_AGE_MS = 30 * 24 * 60 * 60 * 1000;

interface StoredFile {
  key: string;
  path: string;
  data: string;
  updatedAt: number;
}

function openDatabase(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const database = request.result;
      if (!database.objectStoreNames.contains(STORE_NAME)) {
        database.createObjectStore(STORE_NAME, { keyPath: "key" });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("IndexedDB open failed"));
    request.onblocked = () => reject(new Error("IndexedDB open blocked"));
  });
}

function transactionDone(transaction: IDBTransaction): Promise<void> {
  return new Promise((resolve, reject) => {
    transaction.oncomplete = () => resolve();
    transaction.onerror = () =>
      reject(transaction.error ?? new Error("IndexedDB transaction failed"));
    transaction.onabort = () =>
      reject(transaction.error ?? new Error("IndexedDB transaction aborted"));
  });
}

export class IndexedDbFileStore {
  private databasePromise: Promise<IDBDatabase> | null = null;

  constructor(
    private readonly sessionId: string,
    private readonly appId: string,
  ) {}

  private prefix(): string {
    return `${this.sessionId}\u0000${this.appId}\u0000`;
  }

  private key(path: string): string {
    return `${this.prefix()}${path}`;
  }

  private async database(): Promise<IDBDatabase> {
    if (!this.databasePromise) {
      this.databasePromise = openDatabase().then((database) => {
        void this.pruneExpired(database);
        return database;
      });
    }
    return this.databasePromise;
  }

  private async pruneExpired(database: IDBDatabase): Promise<void> {
    const cutoff = Date.now() - MAX_AGE_MS;
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const store = transaction.objectStore(STORE_NAME);
    const request = store.openCursor();
    request.onsuccess = () => {
      const cursor = request.result;
      if (!cursor) {
        return;
      }
      const value = cursor.value as StoredFile;
      if (!value || value.updatedAt < cutoff) {
        cursor.delete();
      }
      cursor.continue();
    };
  }

  async load(): Promise<Record<string, string>> {
    const database = await this.database();
    const transaction = database.transaction(STORE_NAME, "readonly");
    const store = transaction.objectStore(STORE_NAME);
    const prefix = this.prefix();
    const range = IDBKeyRange.bound(prefix, `${prefix}\uffff`);
    const request = store.getAll(range);
    const result = await new Promise<StoredFile[]>((resolve, reject) => {
      request.onsuccess = () => resolve(request.result as StoredFile[]);
      request.onerror = () => reject(request.error ?? new Error("IndexedDB read failed"));
    });
    const files: Record<string, string> = {};
    for (const record of result) {
      files[record.path] = record.data;
    }
    return files;
  }

  async write(path: string, data: string): Promise<void> {
    const database = await this.database();
    const transaction = database.transaction(STORE_NAME, "readwrite");
    transaction.objectStore(STORE_NAME).put({
      key: this.key(path),
      path,
      data,
      updatedAt: Date.now(),
    } satisfies StoredFile);
    await transactionDone(transaction);
  }

  async remove(path: string): Promise<void> {
    const database = await this.database();
    const transaction = database.transaction(STORE_NAME, "readwrite");
    transaction.objectStore(STORE_NAME).delete(this.key(path));
    await transactionDone(transaction);
  }

  async clear(): Promise<void> {
    const database = await this.database();
    const transaction = database.transaction(STORE_NAME, "readwrite");
    const prefix = this.prefix();
    const range = IDBKeyRange.bound(prefix, `${prefix}\uffff`);
    transaction.objectStore(STORE_NAME).delete(range);
    await transactionDone(transaction);
  }
}
