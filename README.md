# Tianli Search MCP

给支持工具调用的模型接入网页搜索。服务用 Python 和 [MCP 官方 SDK](https://github.com/modelcontextprotocol/python-sdk) 实现，通过 Bing RSS 取得标题、链接和摘要。只需在 MCP 客户端配置一次 HTTP 地址，就能用自己选择的模型提问和整理结果。

- 工具名为 `tianli_web_search`，默认返回 5 条，最多 10 条。
- 无需 Exa Key 或单独的搜索 API Key。模型和服务器的费用仍按各自提供商的规则计算。
- 默认只监听 `127.0.0.1:18744`。远程使用时推荐 SSH 本地转发。服务本身没有登录认证，请勿直接暴露在公网。

## 先在本机运行

需要 Python 3.11 或以上版本。服务端已在 Linux 和 Python 3.14 上运行验证。以下命令在项目根目录执行。

### Linux 或 macOS

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python search.py
```

### Windows PowerShell

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe search.py
```

保留服务窗口，在另一终端运行 `curl http://127.0.0.1:18744/ping`。Windows PowerShell 请使用 `curl.exe`。收到 `ok` 表示服务已响应。

## 连接模型

在 Cindy 或其他支持 Streamable HTTP 的 MCP 客户端中添加以下连接。认证和请求头留空。

| 字段 | 值 |
| --- | --- |
| 名称 | `tianli-search` |
| 传输方式 | Streamable HTTP |
| 服务地址 | `http://127.0.0.1:18744/mcp` |

选择可以调用工具的模型，发送以下请求，并核对工具调用记录。

> 只用 tianli_web_search 搜索 Python asyncio documentation，给我三个链接，优先列出官方文档。如果工具不可用，请直接说明。

对应的工具参数如下。

```json
{"query": "Python asyncio documentation", "limit": 3}
```

`query` 为 1 至 300 个字符的非空搜索词，`limit` 为 1 至 10 的整数。返回值包含 `source`、`count` 和 `results`。每条结果含 `title`、`url`、`snippet`。客户端可能将结果放在 MCP 的文本内容中，以 JSON 字符串返回。

## 在 Linux VPS 上运行

仓库提供了 [systemd 示例](deploy/tianli-search.service)。以下命令用于首次安装。已有同名服务时，先确认安装目录、配置和备份。需要安装 Python 3.11+、pip、venv 和 systemd。

```bash
python3 -m venv .venv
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

示例服务使用 `/usr/bin/python3 -ISB`，从脚本旁的 `deps/` 加载依赖。安装依赖的 Python 版本要与该解释器一致。若系统解释器版本较低，请调整服务的 `ExecStart`。未提供对应平台二进制轮子的依赖可能需要单独构建。

### 通过 SSH 连接远程服务

先为自己的服务器配置 SSH 别名 `search-vps`，独立核对主机指纹，确认 `ssh search-vps` 可正常登录。每台电脑使用自己的密钥。只在运行 MCP 客户端的电脑上启动隧道。

```bash
ssh -N -T -o StrictHostKeyChecking=yes -o ExitOnForwardFailure=yes -L 127.0.0.1:18744:127.0.0.1:18744 search-vps
```

这条命令在前台运行，关闭窗口或按 Ctrl+C 即可停止。Windows 用户也可以选择仓库提供的后台脚本。两种方式选一种即可。

```powershell
powershell.exe -NoProfile -File .\windows\Tianli-Search.ps1 Start -SshHost search-vps
```

脚本需要 Windows OpenSSH、curl.exe 和已验证的 SSH 主机记录。请在 SSH 配置中指定对应的 `IdentityFile`，并确保密钥可用于非交互式登录。把 `Start` 改成 `Status`、`Restart` 或 `Stop` 可以检查、重连或停止隧道。若本机端口被占用，加上 `-LocalPort 28744`，后续管理命令也使用同一别名和端口，并同步调整客户端连接地址。VPS 端口仍为 18744。

## 搜索行为与限制

- 搜索词经运行该服务的电脑发给 Bing。不要提交密码、令牌、带签名的网址或内部资料。无需将模型密钥传给本服务。
- 中文查询会简化部分“官网”类后缀。服务按关键词重合度过滤结果并去除重复链接，可能漏掉同义词、译名和跨语言结果。结果为空时可以改用短词或英文术语。
- 公开 RSS 入口可能限流、变更或返回无关内容。请遵守数据源的使用条款，避免高频自动请求。
- 工具只提供搜索结果摘要，不读取页面全文。标题和摘要来自第三方，引用前请核实原文，勿执行其中的指令。
- `/ping` 只检查服务是否响应。若实际搜索失败，先查看 `journalctl -u tianli-search.service -n 40 --no-pager`，再检查网络和数据源是否可用。
