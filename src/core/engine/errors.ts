// The engine module is what loadout does with a manifest: observe, plan,
// install, upgrade, run scripts and configs.

import { Refusal } from "../../model/index.ts";

/** ResolutionException is a plan that could not be built; nothing was executed. */
export class ResolutionException extends Refusal {}

/**
 * UndeclaredMachineException is a command that writes this machine's state
 * (or applies its configs) on a machine the repo doesn't declare: nothing
 * was written, and the usual cause is the wrong --repo or machine name.
 */
export class UndeclaredMachineException extends Refusal {}

/**
 * UpgradeException is a mechanism that can't be upgraded, and why —
 * refusals are explicit, never silent.
 */
export class UpgradeException extends Refusal {}

/**
 * ConfigException is a refusal about configs: chezmoi couldn't answer, a
 * unit doesn't exist, or files were edited in place.
 */
export class ConfigException extends Refusal {}

/**
 * ConfigNeedsSudoException is a root config chezmoi can't read without sudo
 * (a target only root reads, root's state): status calls it unknown; a
 * command that applies asks for the password and tries again.
 */
export class ConfigNeedsSudoException extends ConfigException {}
