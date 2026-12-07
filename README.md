# falkordb-flake

Nix packages and a NixOS service for [FalkorDB](https://github.com/FalkorDB/FalkorDB),
a graph database that runs as a Redis module, and its web interface,
[FalkorDB Browser](https://github.com/FalkorDB/falkordb-browser). The layout
follows nixpkgs conventions so the packages can move there as they are.

| Output | What it is |
|---|---|
| `packages.<system>.falkordb` | The module, at `lib/falkordb.so` |
| `packages.<system>.falkordb-browser` | The web interface, run with `bin/falkordb-browser` |
| `nixosModules.falkordb` | `services.falkordb` |
| `overlays.default` | Both packages |

## Run FalkorDB on NixOS

```nix
{
  # No `inputs.nixpkgs.follows`: the binary cache holds builds against this
  # flake's own nixpkgs, and following yours makes every lookup miss.
  inputs.falkordb.url = "github:stfl/falkordb-flake";

  outputs = { nixpkgs, falkordb, ... }: {
    nixosConfigurations.host = nixpkgs.lib.nixosSystem {
      modules = [
        falkordb.nixosModules.falkordb
        {
          nix.settings = {
            extra-substituters = [ "https://falkordb.cachix.org" ];
            extra-trusted-public-keys = [
              "falkordb.cachix.org-1:y9+T1ioMEUAAyM1uNF+HyUjWOCmUXF/2xRbxIDZPXoA="
            ];
          };

          services.falkordb = {
            enable = true;
            settings = {
              THREAD_COUNT = 8;
              TIMEOUT_MAX = 5000;
            };
          };
        }
      ];
    };
  };
}
```

FalkorDB takes about 25 minutes to build. The `falkordb` Cachix cache serves
both packages for the nixpkgs revision this flake pins; the substituter takes
effect once the host has switched to the configuration that adds it, so the
first switch may still build. For a one-off `nix build` or `nix run`, pass
`--option extra-substituters https://falkordb.cachix.org` and the key with
`--option extra-trusted-public-keys`, or run `cachix use falkordb`.

`settings` takes FalkorDB's
[configuration keys](https://docs.falkordb.com/getting-started/configuration)
by their upstream names and passes them to the module when Redis loads it.
FalkorDB reads no environment variables. Keys changed later with
`GRAPH.CONFIG SET` last only until the next restart.

The service is the Redis instance `services.redis.servers.falkordb`
(`redis-falkordb.service`, port 6379, data in `/var/lib/redis-falkordb`).
Configure Redis itself, such as `bind`, `requirePass` or `openFirewall`, there.
`services.redis.package` is shared by every Redis instance on the host; see
[ADR 0001](docs/adr/0001-wrap-redis-servers.md).

## Run FalkorDB Browser

FalkorDB Browser is licensed under the SSPL, which nixpkgs counts as unfree, so
allow it first (`nixpkgs.config.allowUnfree` or an `allowUnfreePredicate`). It
connects to any FalkorDB server the user names at login, local or remote.

```sh
AUTH_SECRET=$(openssl rand -hex 32) \
ENCRYPTION_KEY=$(openssl rand -hex 32) \
API_TOKEN_STORAGE_PATH=$HOME/.local/state/falkordb-browser/api_tokens.json \
HOSTNAME=127.0.0.1 PORT=3000 \
  nix run github:stfl/falkordb-flake#falkordb-browser
```

Keep `AUTH_SECRET` and `ENCRYPTION_KEY` stable across restarts: the first
signs sessions, the second encrypts stored credentials. Upstream's
[configuration reference](https://github.com/FalkorDB/falkordb-browser/blob/staging/docs/configuration.md)
lists the other variables.

## Updates

Each package carries an `update.sh` (its `passthru.updateScript`) that moves it
to the newest upstream release. `scripts/release-bump.sh` runs the
**Release bump**: only when FalkorDB has a new v6 release does it move the
nixpkgs input, `falkordb` and `falkordb-browser` together.

```sh
nix develop --command scripts/release-bump.sh
nix flake check
```

## CI

Both workflows start only by hand (`workflow_dispatch`):

- `build` runs `nix flake check` (packages and the NixOS test) for x86_64-linux
  on a self-hosted runner labelled `falkordb`, and optionally builds
  aarch64-linux on a GitHub-hosted arm runner.
- `release-bump` runs the release bump, checks the result and opens a pull
  request.

Outputs are pushed to the `falkordb` Cachix cache when the repository has a
`CACHIX_AUTH_TOKEN` secret. With `cache.nixos.org` set as the cache's upstream,
Cachix skips paths that are already there.

The repository requires approval before workflows from outside contributors
run, so a fork's pull request cannot reach the self-hosted runner unreviewed.
