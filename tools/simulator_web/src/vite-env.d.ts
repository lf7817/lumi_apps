/// <reference types="vite/client" />

declare module "virtual:lumi-apps" {
  import type { BundledApp } from "./protocol";
  export const apps: BundledApp[];
}

declare module "virtual:lumi-app-sources" {
  import type { AppSourceRecord } from "../build/apps";
  export const appSources: Record<string, AppSourceRecord>;
}

declare module "virtual:lumi-runtime" {
  const runtimeSource: string;
  export default runtimeSource;
}

declare module "*.wasm?url" {
  const url: string;
  export default url;
}
