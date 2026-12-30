declare module 'virtual:lumi-apps' {
  import type { BundledApp } from './protocol'

  export const apps: BundledApp[]
}

declare module 'virtual:lumi-app-sources' {
  export const appSources: Record<
    string,
    {
      id: string
      name: string
      main: string
      version: string
      capabilities: string[]
      files: Record<string, string>
    }
  >
}

declare module 'virtual:lumi-runtime' {
  const runtime: string
  export default runtime
}
