// The chezmoi bun embeds (chezmoi.ts): an import of it is the file's path.
declare module "*/build/chezmoi/chezmoi" {
  const path: string;
  export default path;
}
