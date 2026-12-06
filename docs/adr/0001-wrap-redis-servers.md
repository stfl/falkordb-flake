# `services.falkordb` wraps `services.redis.servers.falkordb`

`services.falkordb` declares a named instance of the nixpkgs Redis module and
adds the **FalkorDB module** to its `loadmodule` setting, instead of running a
systemd unit of its own. The Redis module already handles the user, state
directory, socket, firewall, password and config rendering, and nixpkgs
reviewers favour reuse over a second Redis launcher; `loops-server` loads
RedisBloom the same way.

## Consequences

`services.redis.package` is global, so every Redis instance on a host runs the
same **Server** build. A host cannot run FalkorDB on Valkey while its other
instances run Redis, or the reverse. Only the `falkordb` instance loads the
module; other instances stay plain Redis.

## Considered Options

- **Standalone systemd unit** with its own `package` option: frees the
  **Server** choice per instance, at the cost of reimplementing what the Redis
  module provides.
