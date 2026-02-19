# Proxmox VE Fail2ban 一键管理脚本（中文）

这是一个面向生产环境的交互式脚本，用于在 Proxmox VE 上快速管理 Fail2ban，包含安装配置、查看封禁、解封 IP、卸载等功能。

## 功能说明

- 一键安装并配置 Fail2ban（保护 `22` 和 `8006` 端口）
- 支持白名单 IP（防止误封）
- 查询各 jail 的封禁 IP
- 解封指定 IP
- 完全卸载 Fail2ban（含配置清理）

## 使用前提

- 系统：Debian / Ubuntu / Proxmox VE
- 需要 `root` 权限（或 `sudo`）
- 可访问软件源（用于安装 `fail2ban`）

## 一键执行（复制回车即可）

> 直接从你的 GitHub 仓库 `csznet/pve2ban` 拉取并执行，无需先 `git clone`。

```bash
curl -fsSL https://raw.githubusercontent.com/csznet/pve2ban/main/ban.sh | sudo bash
```

如果你的环境没有 `curl`，可用：

```bash
wget -qO- https://raw.githubusercontent.com/csznet/pve2ban/main/ban.sh | sudo bash
```

---

## 本地执行（已克隆仓库时）

```bash
cd /workspaces/pve2ban && sudo bash ban.sh
```

## 运行后菜单

脚本启动后会显示菜单：

- `1` 安装并配置防护策略（22 + 8006）
- `2` 查询所有被封禁的 IP
- `3` 解封指定 IP
- `4` 完全卸载 Fail2ban
- `0` 退出

## 常见说明

- 首次安装时会提示输入白名单 IP，可输入多个（空格分隔）。
- 如果直接回车，默认仅放行 `127.0.0.1/8` 和 `::1`。
- 脚本为交互式执行，按提示输入即可。
