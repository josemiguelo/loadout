// This repo's machines: by hostname, extending {{.ParentName}}'s profiles, imported
// from its checkout.
import { machine } from "loadout";
// import { aProfile } from "parent/machines/profiles/a.profile.loadout.ts";
// Installers are {{.ParentName}}'s too: import one where it declares it.

machine("{{.Hostname}}", {
  // extends: [aProfile],
});
