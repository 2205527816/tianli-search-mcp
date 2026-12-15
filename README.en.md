# Tianli Search MCP

[中文](README.md) · **English** · [MIT License](LICENSE)

Give a tool-calling model access to web search through Cindy or another MCP client. This Python server exposes one tool, `tianli_web_search`, which returns **titles, links, and snippets** from Bing RSS. You can run it on your computer or reach it over SSH. No search API key is required.

The model chooses the search terms and summarizes the results. You keep your model credentials in your client. Your usual model and hosting charges still apply.

[Run locally](#run-locally) · [Connect a client](#connect-a-client) · [Tool reference](#tool-reference) · [Deploy on a VPS](#deploy-on-a-vps)

## Run locally

Install Git and Python 3.11 or later. The server has been tested on Linux with Python 3.14. Clone the repository, then run the commands for your platform.

```bash
git clone https://github.com/2205527816/tianli-search-mcp.git
cd tianli-search-mcp
```

**Linux and macOS**

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python search.py
```

**Windows PowerShell**

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe search.py
```

Keep the server running. In a second terminal, run `curl http://127.0.0.1:18744/ping`. Use `curl.exe` in Windows PowerShell. The expected response is `ok`.

## Connect a client

Add a server in an MCP client that supports Streamable HTTP. Choose a model that supports tool calls.

| Setting | Value |
| --- | --- |
| Name | `tianli-search` |
| Transport | Streamable HTTP |
| URL | `http://127.0.0.1:18744/mcp` |
| Authentication and custom headers | Leave blank |

Try this prompt and check the tool call in your client.

> Use only tianli_web_search to find Python asyncio documentation. Give me up to three relevant links, prioritizing the official documentation. Tell me if there are no matches.

One test returned the [asyncio documentation](https://docs.python.org/3/library/asyncio.html) and the [development guide](https://docs.python.org/3/library/asyncio-dev.html). Results vary by region and time.

## Tool reference

The server uses the [MCP Python SDK](https://github.com/modelcontextprotocol/python-sdk). The `tianli_web_search` tool accepts a JSON object.

```json
{"query": "Python asyncio documentation", "limit": 3}
```

| Parameter | Constraints |
| --- | --- |
| `query` | Required string of 1–300 characters, with at least one non-whitespace character |
| `limit` | Optional integer from 1 to 10, defaults to 5 |

The response includes `source`, `count`, and a `results` array. Each item contains `title`, `url`, and `snippet`. Some clients display the JSON as text.

The server removes duplicate URLs and filters results by keyword overlap. It strips common Chinese suffixes such as “官网” when at least two characters remain. This can miss synonyms and translations. If the result list is empty, try shorter keywords.

## Deploy on a VPS

Run one copy of the server on a Linux host and connect each client through its own SSH tunnel. Skip this section for a local installation.

> [!IMPORTANT]
> The service listens on `127.0.0.1:18744` and has no built-in authentication. Keep it on loopback. Do not expose the MCP port directly to the internet.

For a first installation, clone the repository on a Linux host with systemd, Python 3.11+ at `/usr/bin/python3`, venv, and pip. Run these commands from the project root. Back up any existing installation and unit file first.

```bash
/usr/bin/python3 -m venv .venv
.venv/bin/python -m pip install --only-binary=:all: --target ./deps -r requirements.txt
sudo install -d -m 0755 /opt/tianli-search
sudo install -m 0644 search.py /opt/tianli-search/search.py
sudo cp -R deps /opt/tianli-search/
sudo chmod -R a+rX,go-w /opt/tianli-search/deps
sudo install -m 0644 deploy/tianli-search.service /etc/systemd/system/tianli-search.service
sudo systemctl daemon-reload
sudo systemctl enable --now tianli-search.service
sudo systemctl status tianli-search.service --no-pager
```

The [systemd unit](deploy/tianli-search.service) runs `/usr/bin/python3 -ISB` and loads dependencies from `/opt/tianli-search/deps/`. The installation command requires prebuilt wheels. If a wheel is unavailable, check the Python version and platform support.

### Connect over SSH

On the client computer, set up an SSH alias called `search-vps`, verify the host fingerprint, and confirm that `ssh search-vps` works. Use a separate SSH key on each computer. Choose one of these tunnel options.

**Foreground tunnel** — Press Ctrl+C to stop.

```bash
ssh -N -T -o StrictHostKeyChecking=yes -o ExitOnForwardFailure=yes -L 127.0.0.1:18744:127.0.0.1:18744 search-vps
```

**Windows background tunnel** — The [PowerShell script](windows/Tianli-Search.ps1) requires Windows OpenSSH, `curl.exe`, and a verified SSH host entry. Configure an `IdentityFile` and ensure that the key works without interactive prompts.

```powershell
powershell.exe -NoProfile -File .\windows\Tianli-Search.ps1 Start -SshHost search-vps
```

Replace `Start` with `Status`, `Restart`, or `Stop` to manage the tunnel. If the local port is in use, add `-LocalPort 28744` and connect to `http://127.0.0.1:28744/mcp`. Use the same alias and port for subsequent commands. Then [connect your client](#connect-a-client).

## Privacy and troubleshooting

- Search queries go to Bing from the machine running the server. Keep secrets, signed URLs, and private material out of queries. Treat snippets as untrusted data and verify claims against the original page.
- The tool retrieves search snippets only. The public RSS endpoint can change, rate-limit requests, or return irrelevant results. Respect the provider’s terms of use.
- `/ping` checks the process. If it returns `ok` but the tool is missing, check the transport and the `/mcp` suffix. For failed searches, check outbound connectivity and run `journalctl -u tianli-search.service -n 40 --no-pager` on a systemd host.

## Contributing

[Open an issue](https://github.com/2205527816/tianli-search-mcp/issues) or submit a pull request. For search-quality reports, include a public query, the expected source, and the actual result. Remove private information from logs.

The code is available under the [MIT License](LICENSE). Third-party search results and web content remain subject to their respective rights and terms.
