import { execFile } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

interface PackOfficialDapOptions {
  appDir: string;
  appId: string;
  packerPath: string;
}

export async function packOfficialDap(
  options: PackOfficialDapOptions,
): Promise<Uint8Array> {
  const outputDirectory = await mkdtemp(
    path.join(tmpdir(), "lumi-official-dap-"),
  );
  try {
    await execFileAsync(
      "python3",
      [options.packerPath, options.appDir, "-o", outputDirectory],
      {
        encoding: "utf8",
        maxBuffer: 2 * 1024 * 1024,
      },
    );
    return new Uint8Array(
      await readFile(path.join(outputDirectory, `${options.appId}.dap`)),
    );
  } catch (error) {
    const failure = error as {
      message?: string;
      stdout?: string;
      stderr?: string;
    };
    const details = [failure.stderr, failure.stdout]
      .filter((value): value is string => Boolean(value?.trim()))
      .join("\n")
      .trim();
    throw new Error(
      details ||
        failure.message ||
        `Official DAP packer failed for ${options.appId}`,
    );
  } finally {
    await rm(outputDirectory, { recursive: true, force: true });
  }
}
