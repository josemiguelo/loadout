// The SDKs' text, which bun inlines (`bun build --compile` too): what
// manifests (`"loadout"`) and TypeScript scripts (`"loadout/script"`)
// import. Its own module, so main.ts's run of a file loads nothing more.
// TypeScript types these imports as the modules themselves, which have no default.
// @ts-expect-error a text import's default is the file's text
import SDKText from "../../compile/sdk/loadout.sdk.ts" with { type: "text" };
// @ts-expect-error a text import's default is the file's text
import ScriptSDKText from "../../compile/sdk/loadout.script.ts" with { type: "text" };

/**
 * sdkModules is each SDK module's name and source text, embedded in the
 * binary. A repo holds only their types (compile's typesFile).
 */
export const sdkModules: readonly (readonly [name: string, text: string])[] = [
  ["loadout", SDKText as string],
  ["loadout/script", ScriptSDKText as string],
];
