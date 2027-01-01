# pxd

轻量面板一键脚本，fork 自甬哥的 [x-ui-yg](https://github.com/yonggekkk/x-ui-yg)（基于 v26.6.18），只做一件事：**把面板进程名从 `x-ui` 改成 `pxd`**。

有些虚拟机厂家会在宿主机层面禁止 LXC 容器里运行名为 `x-ui` / `3x-ui` 的进程，这个脚本本身很适合 LXC 里跑，所以改名版把所有运行时名字都换掉：

| 项目 | 原版 | pxd 版 |
|---|---|---|
| 面板进程名 | `x-ui` | `pxd` |
| systemd 服务 | `x-ui.service` | `pxd.service` |
| Alpine OpenRC 服务 | `x-ui` | `pxd` |
| 快捷命令 | `x-ui` | `pxd` |
| 安装目录 | `/usr/local/x-ui` | `/usr/local/pxd` |
| 面板二进制 | `/usr/local/x-ui/x-ui` | `/usr/local/pxd/pxd` |
| 订阅目录 | `/root/webxui` | `/root/webpxd` |
| WARP-plus 进程 | `xuiwpph` | `pxdwpph` |
| 数据库文件 | `/etc/x-ui-yg/x-ui-yg.db` | `/etc/pxd/pxd.db` |

安装时如果检测到旧版 `x-ui` 服务，会先停掉并删除其服务与快捷命令，避免残留 `x-ui` 进程；数据库目录保留，面板数据不丢。

## 一键脚本

```bash
bash <(wget -qO- https://raw.githubusercontent.com/ytjk/pxd/main/install.sh)
```

或

```bash
bash <(curl -Ls https://raw.githubusercontent.com/ytjk/pxd/main/install.sh)
```

安装后输入 `pxd` 进入管理菜单，菜单功能与原版一致（安装、卸载、Argo 隧道、订阅链接、hy2 端口跳跃、Acme 证书、Warp 等）。脚本自更新（菜单 6）也已指向本仓库，不会更新回原版。

验证进程名：

```bash
pgrep -a -x pxd
ps aux | grep -i x-ui   # 应无面板进程
```

## 说明

- 面板包固定在本仓库的 [v1.1.1 Release](https://github.com/ytjk/pxd/releases/tag/v1.1.1)（`pxd-linux-amd64.tar.gz` / `pxd-linux-arm64.tar.gz`），安装脚本只从自己仓库下载，不随上游变化；下载后在本地改名为 `pxd` 再启动。面板功能与上游一致，二进制未开源，介意者请勿使用。
- 数据库实际文件是 `/etc/pxd/pxd.db`。上游二进制写死的路径 `/etc/x-ui-yg/x-ui-yg.db` 保留为指向它的软链接，安装/升级时自动迁移已有数据（含 `-wal`/`-shm`/`-journal`），面板备份下载的文件名可能仍显示旧名，内容就是这个库。
- Xray 子进程名仍为 `xray-linux-amd64` / `xray-linux-arm64`，Argo 的 `cloudflared` 也不变，它们不叫 x-ui。
- 支持纯 IPv4、纯 IPv6、AMD64、ARM64，支持 Alpine，推荐最新 Ubuntu。

## 上游与教程

- 上游项目：[yonggekkk/x-ui-yg](https://github.com/yonggekkk/x-ui-yg)
- 博客说明：https://ygkkk.blogspot.com/2023/05/reality-xui-chatgpt.html
- 视频教程：https://www.youtube.com/playlist?list=PLMgly2AulGG_Affv6skQXWnVqw7XWiPwJ
- 参考项目：[vaxilu/x-ui](https://github.com/vaxilu/x-ui)、[MHSanaei/3x-ui](https://github.com/MHSanaei/3x-ui)、[qist/xray-ui](https://github.com/qist/xray-ui)、[bepass-org/warp-plus](https://github.com/bepass-org/warp-plus)
