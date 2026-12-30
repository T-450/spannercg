# PROTOTYPE: SpannerCG + Spanner Omni in containers

Throwaway code, not production. Delete it once its answer is folded into real code.

**Question:** can SpannerCG run as containers on one machine, with several repos, MCP and a dashboard, and no Google Cloud project?

**Answer: yes, with no changes to `src/`.**

## Run it

Needs Docker with Compose, an x86-64 machine, 4 vCPUs and 16 GB of RAM (what Google recommends for 4 vCPUs), and kernel IPv6 support. Check IPv6 with `ls /proc/net/if_inet6`.

```bash
./proto.sh                          # build, start, index two sample repos
./proto.sh index ~/code/api me/api  # publish your own repo
./proto.sh state                    # containers and indexed repos
./proto.sh down                     # stop, keep data
./proto.sh wipe                     # stop, delete data
```

Dashboard: <http://127.0.0.1:7317/> (change the port with `DASHBOARD_PORT`).

To connect an agent, start the stack and use this MCP command:

```json
{ "mcpServers": { "spannercg": { "command": "/path/to/proto.sh", "args": ["mcp", "/path/to/repo"] } } }
```

## What it settled

- **Networking:** SpannerCG accepts only loopback Omni endpoints, so `omni:15000` is rejected. Sharing Omni's network namespace (`network_mode: "service:omni"`) solves it.
- **Dashboard:** it binds to `127.0.0.1` with no CLI option to change that. `dashboard.cjs` forwards a port to it. The real fix is a `--host` flag.
- **Startup:** `spannercg setup` does not retry a refused connection, so `wait-for-omni.cjs` waits first.
- **Google probing:** the Spanner client looks for a cloud metadata server even in Omni mode. `METADATA_SERVER_DETECTION=none` stops it.

## Limits

- `proto.sh index` stores source code in the Omni volume, so agents can read it without the repo mounted.
- The Omni developer edition is for non-production use. See the [editions overview](https://docs.cloud.google.com/spanner-omni/editions-overview).
- Tested only with tiny sample repos, in a sandbox without IPv6 where a test-only shim mapped Omni's IPv6 sockets to IPv4. It has not been run on an unmodified host.
