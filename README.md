# flux-panel转发面板 哆啦A梦转发面板

> **本分支说明（`forward-list-batch-207`）**：基于上游 `2.0.7-beta`，在转发页新增**列表视图 + 批量删除**功能（见下方“本分支新增功能”）。后端、数据库、节点均未改动。线上部署 `panel.trunion.cc` 运行的就是本分支的代码。上游 `main` 分支目前仍为 `1.4.3`，与本分支的数据库结构不同（`1.4.3` 用 MySQL，`2.0.7-beta` 用 SQLite），不要混用两个分支的部署文件。手动部署与配置见 [手动配置指南](./手动配置指南.md)。

# 赞助商
<p align="center">
  <a href="https://vps.town" style="margin: 0 20px; text-align:center;">
    <img src="./doc/vpstown.png" width="300">
  </a>

  <a href="https://whmcs.as211392.com" style="margin: 0 20px; text-align:center;">
    <img src="./doc/as211392.png" width="300">
  </a>
</p>


本项目基于 [go-gost/gost](https://github.com/go-gost/gost) 和 [go-gost/x](https://github.com/go-gost/x) 两个开源库，实现了转发面板。
---
## 特性

- 支持按 **隧道账号级别** 管理流量转发数量，可用于用户/隧道配额控制
- 支持 **TCP** 和 **UDP** 协议的转发
- 支持两种转发模式：**端口转发** 与 **隧道转发**
- 可针对 **指定用户的指定隧道进行限速** 设置
- 支持配置 **单向或双向流量计费方式**，灵活适配不同计费模型
- 提供灵活的转发策略配置，适用于多种网络场景

## 本分支新增功能（2.0.7-beta + 列表视图与批量删除）

仅改了前端一个文件 `vite-frontend/src/pages/forward.tsx`，后端接口、数据库、节点都不用动。

- **列表视图**：转发页右上角的视图切换在原有“分组 / 直接”之外新增“列表”模式，一行一条转发，适合转发数量多的时候快速浏览；当前视图保存在浏览器 `localStorage`（`forward-view-mode`）中。
- **批量删除**：列表视图中勾选多条转发后，点“批量删除”，确认后逐条调用已有的 `POST /forward/delete` 接口删除；某条删失败会继续留在选中状态，不会自动强删，也不会中断其余条目的删除。

> 注意：官方预构建前端镜像 `bqlpfy/vite-frontend:2.0.7-beta` 不包含本分支功能，想用列表视图与批量删除，必须按 [手动配置指南](./手动配置指南.md) 从本分支源码构建前端镜像。

## 部署流程
---
### Docker Compose部署
#### 快速部署
面板端(稳定版)：
```bash
curl -L https://raw.githubusercontent.com/bqlpfy/flux-panel/refs/heads/main/panel_install.sh -o panel_install.sh && chmod +x panel_install.sh && ./panel_install.sh
```
节点端(稳定版)：
```bash
curl -L https://raw.githubusercontent.com/bqlpfy/flux-panel/refs/heads/main/install.sh -o install.sh && chmod +x install.sh && ./install.sh

```

面板端(开发版)：
```bash
curl -L https://raw.githubusercontent.com/bqlpfy/flux-panel/refs/heads/beta/panel_install.sh -o panel_install.sh && chmod +x panel_install.sh && ./panel_install.sh
```
节点端(开发版)：
```bash
curl -L https://raw.githubusercontent.com/bqlpfy/flux-panel/refs/heads/beta/install.sh -o install.sh && chmod +x install.sh && ./install.sh

```

> 上面的一键脚本安装的是上游官方版本，不含本分支的列表视图与批量删除功能。部署本分支请按 [手动配置指南](./手动配置指南.md) 操作：下载本分支的 `docker-compose-v4.yml`，写好 `.env`（`JWT_SECRET`、`FRONTEND_PORT`、`BACKEND_PORT`），`docker compose up -d` 启动；前端镜像需从本分支源码构建。

#### 2.0.7-beta 部署要点

- 数据库为 **SQLite**：后端通过 `DB_PATH=/app/data/gost.db` 使用 `sqlite_data` 数据卷，不再需要 MySQL。
- 默认端口：前端 `6366`、后端 `6365`（可在 `.env` 中用 `FRONTEND_PORT` / `BACKEND_PORT` 修改）。
- 后端健康检查：`GET /flow/test` 返回 `test` 即为正常。

#### 默认管理员账号

- **账号**: admin_user
- **密码**: admin_user

> ⚠️ 首次登录后请立即修改默认密码！


## 免责声明

本项目仅供个人学习与研究使用，基于开源项目进行二次开发。  

使用本项目所带来的任何风险均由使用者自行承担，包括但不限于：  

- 配置不当或使用错误导致的服务异常或不可用；  
- 使用本项目引发的网络攻击、封禁、滥用等行为；  
- 服务器因使用本项目被入侵、渗透、滥用导致的数据泄露、资源消耗或损失；  
- 因违反当地法律法规所产生的任何法律责任。  

本项目为开源的流量转发工具，仅限合法、合规用途。  
使用者必须确保其使用行为符合所在国家或地区的法律法规。  

**作者不对因使用本项目导致的任何法律责任、经济损失或其他后果承担责任。**  
**禁止将本项目用于任何违法或未经授权的行为，包括但不限于网络攻击、数据窃取、非法访问等。**  

如不同意上述条款，请立即停止使用本项目。  

作者对因使用本项目所造成的任何直接或间接损失概不负责，亦不提供任何形式的担保、承诺或技术支持。  


请务必在合法、合规、安全的前提下使用本项目。  

---
## ⭐ 喝杯咖啡！（USDT）

| 网络       | 地址                                                                 |
|------------|----------------------------------------------------------------------|
| BNB(BEP20) | `0x755492c03728851bbf855daa28a1e089f9aca4d1`                          |
| TRC20      | `TYh2L3xxXpuJhAcBWnt3yiiADiCSJLgUm7`                                  |
| Aptos      | `0xf2f9fb14749457748506a8281628d556e8540d1eb586d202cd8b02b99d369ef8`  |

[![Star History Chart](https://api.star-history.com/svg?repos=bqlpfy/flux-panel&type=Date)](https://www.star-history.com/#bqlpfy/flux-panel&Date)
