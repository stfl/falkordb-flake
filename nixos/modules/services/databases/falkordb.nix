{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.falkordb;

  renderValue = v: if lib.isBool v then (if v then "yes" else "no") else toString v;

  moduleArgs = lib.concatStringsSep " " (
    lib.mapAttrsToList (name: value: "${name} ${renderValue value}") (
      lib.filterAttrs (_: v: v != null) cfg.settings
    )
  );

  mkSetting =
    type: description:
    lib.mkOption {
      type = lib.types.nullOr type;
      default = null;
      inherit description;
    };
in
{
  options.services.falkordb = {
    enable = lib.mkEnableOption "FalkorDB, a graph database running as a Redis module";

    package = lib.mkPackageOption pkgs "falkordb" { };

    settings = lib.mkOption {
      default = { };
      description = ''
        Module arguments passed to FalkorDB when the server loads it. Keys use
        upstream's names; see
        <https://docs.falkordb.com/getting-started/configuration>. Booleans
        render as `yes`/`no`; `null` leaves a key at upstream's default.

        The Redis instance itself is configured through
        {option}`services.redis.servers.falkordb`.
      '';
      example = {
        THREAD_COUNT = 8;
        TIMEOUT_MAX = 5000;
        CMD_INFO = false;
      };
      type = lib.types.submodule {
        freeformType = lib.types.attrsOf (
          lib.types.nullOr (
            lib.types.oneOf [
              lib.types.bool
              lib.types.int
              lib.types.str
            ]
          )
        );

        options = {
          THREAD_COUNT = mkSetting lib.types.ints.positive "Number of threads that execute queries. Upstream defaults to the number of logical cores.";
          OMP_THREAD_COUNT = mkSetting lib.types.ints.positive "Maximum number of OpenMP threads one query may use.";
          CACHE_SIZE = mkSetting lib.types.ints.positive "Number of compiled queries cached per thread.";
          TIMEOUT_DEFAULT = mkSetting lib.types.ints.unsigned "Default query timeout in milliseconds; `0` disables it.";
          TIMEOUT_MAX = mkSetting lib.types.ints.unsigned "Upper bound in milliseconds for any query timeout; `0` disables it.";
          RESULTSET_SIZE = mkSetting lib.types.int "Maximum number of records a query returns; `-1` means unlimited.";
          MAX_QUEUED_QUERIES = mkSetting lib.types.ints.positive "Maximum number of queries waiting for a thread.";
          QUERY_MEM_CAPACITY = mkSetting lib.types.ints.unsigned "Maximum memory in bytes one query may use; `0` means unlimited.";
          IMPORT_FOLDER = mkSetting lib.types.str "Directory `LOAD CSV` reads `file://` URIs from.";
        };
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.redis.servers.falkordb = {
      enable = true;
      port = lib.mkDefault 6379;
      settings.loadmodule = [
        (lib.concatStringsSep " " (
          [ "${cfg.package}/lib/falkordb.so" ] ++ lib.optional (moduleArgs != "") moduleArgs
        ))
      ];
    };

    # The Redis unit denies @resources. FalkorDB's OpenMP runtime pins its
    # threads with sched_setaffinity while the module loads, so the filter
    # kills the server with SIGSYS unless that call is let through.
    systemd.services.redis-falkordb.serviceConfig.SystemCallFilter = lib.mkAfter [
      "sched_setaffinity"
    ];
  };

  meta.maintainers = with lib.maintainers; [ stfl ];
}
