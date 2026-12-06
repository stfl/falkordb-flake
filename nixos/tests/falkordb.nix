{ lib, ... }:

{
  name = "falkordb";
  meta.maintainers = with lib.maintainers; [ stfl ];

  nodes.machine = {
    services.falkordb = {
      enable = true;
      settings = {
        THREAD_COUNT = 2;
        TIMEOUT_MAX = 5000;
        CMD_INFO = false;
      };
    };
  };

  testScript = ''
    machine.wait_for_unit("redis-falkordb.service")
    machine.wait_for_open_port(6379)

    machine.succeed("redis-cli MODULE LIST | grep -i graph")

    machine.succeed(
        "redis-cli GRAPH.QUERY social \"CREATE (:Person {name: 'Ada'})-[:KNOWS]->(:Person {name: 'Grace'})\""
    )
    result = machine.succeed(
        "redis-cli GRAPH.QUERY social \"MATCH (a:Person)-[:KNOWS]->(b:Person) RETURN b.name\""
    )
    assert "Grace" in result, result

    for key, expected in [("THREAD_COUNT", "2"), ("TIMEOUT_MAX", "5000"), ("CMD_INFO", "0")]:
        got = machine.succeed(f"redis-cli GRAPH.CONFIG GET {key}").split()
        assert got == [key, expected], got
  '';
}
