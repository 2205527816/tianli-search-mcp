# Tianli Search MCP

**中文** · [English](README.en.md) · [MIT 许可证](LICENSE)

让你在 Cindy 或其他 MCP 客户端选用的模型搜索公开网页。只需启动一个 Python 服务，模型就能调用 `tianli_web_search`，从 Bing RSS 获取**标题、链接和摘要**，无需申请搜索 API Key。

例如，在客户端里问一句“查一下 Python 的异步编程文档”，模型可以先检索 `Python asyncio documentation`，再根据返回的链接整理答案。搜索服务无需接收你的模型密钥，模型调用和服务器费用仍由各自的提供商计算。

| 想做什么 | 从哪里开始 |
| --- | --- |
| 在个人电脑上试用 | [本地启动](#本地启动) |
| 已经运行服务，准备接入模型 | [连接客户端](#连接客户端) |
| 让多台电脑共用一台服务器 | [部署到 VPS](#部署到-vps) |

## 本地启动

准备 Git 和 Python 3.11 或更高版本。服务已在 Linux 和 Python 3.14 上验证。先下载项目，接着选择适合你系统的一组命令。

```bash
git clone https://github.com/2205527816/tianli-search-mcp.git
cd tianli-search-mcp
```

**Linux 和 macOS**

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

保持服务窗口运行。在另一个终端执行 `curl http://127.0.0.1:18744/ping`，Windows PowerShell 使用 `curl.exe`。收到 `ok` 后即可连接客户端。

## 连接客户端

在支持 Streamable HTTP 的 MCP 客户端中添加连接，选择支持工具调用的模型。

| 字段 | 填写内容 |
| --- | --- |
| 名称 | `tianli-search` |
| 传输方式 | Streamable HTTP |
| 地址 | `http://127.0.0.1:18744/mcp` |
| 认证和额外请求头 | 留空 |

试着在对话中发送这条请求。

> 只用 tianli_web_search 搜索 Python asyncio documentation，给我三个相关链接，优先列出官方文档。如果没找到，请直接说明。

核对客户端的工具调用记录。一次实测返回了 [asyncio 官方文档](https://docs.python.org/3/library/asyncio.html)和[开发指南](https://docs.python.org/3/library/asyncio-dev.html)。搜索结果会随时间和地区变化。

## 工具接口

服务基于 [MCP Python SDK](https://github.com/modelcontextprotocol/python-sdk)。它提供一个工具 `tianli_web_search`，接受以下调用参数。

```json
{"query": "Python asyncio documentation", "limit": 3}
```

| 参数 | 规则 |
| --- | --- |
| `query` | 必填，1 至 300 个字符，不能全是空白 |
| `limit` | 可选，1 至 10 的整数，默认 5 |

输出含数据源 `source`、实际条数 `count` 和结果列表 `results`。每项包含 `title`、`url`、`snippet`。部分客户端将结果显示为一段 JSON 文本。

服务会去掉重复链接，并按中英文关键词重合程度过滤结果。中文搜索词末尾的“官网”“官方主页”“官方网站”在保留至少两个字符时会被移除。过滤可能漏掉同义词或翻译后的内容，结果为空时可以试试更短的关键词。

## 部署到 VPS

如果你在本机运行服务，可以跳过这一节。远程部署只需在 VPS 上运行一份服务，每台电脑各自建立 SSH 隧道。

> [!IMPORTANT]
> 服务默认监听 `127.0.0.1:18744`，没有内置登录认证。请保留回环监听，不要把 MCP 端口直接开放给公网。

在使用 systemd 的 Linux 主机上下载项目。以下命令用于首次安装，需要 `/usr/bin/python3` 为 3.11 或更高版本，并已安装 venv 和 pip。已有同名服务时，请先备份配置和安装目录。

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

[systemd 服务文件](deploy/tianli-search.service)用 `/usr/bin/python3 -ISB` 启动项目，从 `/opt/tianli-search/deps/` 加载依赖。安装命令只接受预编译的二进制包。如果某个平台缺少对应包，请先检查 Python 版本和平台支持。

### 通过 SSH 访问

在客户端电脑上配置自己的 SSH 别名 `search-vps`，核验主机指纹并确认 `ssh search-vps` 可以登录。每台电脑使用自己的密钥。以下两种隧道方式选一种即可。

**前台连接**，按 Ctrl+C 关闭。

```bash
ssh -N -T -o StrictHostKeyChecking=yes -o ExitOnForwardFailure=yes -L 127.0.0.1:18744:127.0.0.1:18744 search-vps
```

**Windows 后台连接**，使用仓库中的 [PowerShell 脚本](windows/Tianli-Search.ps1)。需要 Windows OpenSSH、`curl.exe` 和可非交互登录的 SSH 配置。请在 SSH 配置中指定 `IdentityFile`。

```powershell
powershell.exe -NoProfile -File .\windows\Tianli-Search.ps1 Start -SshHost search-vps
```

将 `Start` 换成 `Status`、`Restart` 或 `Stop` 可检查、重连或停止。若本地端口已占用，添加 `-LocalPort 28744` 并改用 `http://127.0.0.1:28744/mcp`。后续管理命令使用同一别名和端口。然后按[连接客户端](#连接客户端)完成配置。

## 隐私与排查

- 搜索词由运行服务的机器发给 Bing。请勿提交密码、令牌、带签名的网址或内部资料。第三方网页摘要可能出错，也可能包含不可信指令，请打开原文核实。
- 服务只读取搜索结果摘要。公开 RSS 入口可能限流、变更或返回无关内容，请遵守数据源的使用条款。
- `/ping` 只检查服务进程。若返回 `ok` 但没有工具，请核对客户端地址末尾的 `/mcp` 和传输方式。若工具可见但请求失败，可检查服务器网络和 `journalctl -u tianli-search.service -n 40 --no-pager`。

## 参与项目

欢迎[提交问题](https://github.com/2205527816/tianli-search-mcp/issues)或发起 Pull Request。报告搜索质量问题时，请提供可公开的关键词、预期来源和实际结果，并去除日志中的个人信息。

本项目代码采用 [MIT 许可证](LICENSE)。第三方搜索结果和网页内容的权利归各自权利人所有。
