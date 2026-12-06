# FalkorDB flake

Nix packages and a NixOS service for the FalkorDB graph database and its web
interface, shaped for inclusion in nixpkgs.

## Language

**FalkorDB module**:
The shared library that adds graph commands to a **Server**. It is not a
program of its own: it only runs when a **Server** loads it.
_Avoid_: FalkorDB binary, falkordb server

**Server**:
The Redis or Valkey process that loads the **FalkorDB module** and stores the
graphs.
_Avoid_: Redis backend, database host

**Module arguments**:
The key-value pairs handed to the **FalkorDB module** when the **Server** loads
it; the only persistent way to configure FalkorDB.
_Avoid_: environment variables, FalkorDB config file

**Release bump**:
The single update that moves the nixpkgs input, the **FalkorDB module** and the
**Browser** together, made only when FalkorDB publishes a new release.
_Avoid_: update, refresh

**Browser**:
The web interface for querying and visualising graphs on any reachable
**Server**, local or remote.
_Avoid_: falkordb-ui, UI, dashboard
