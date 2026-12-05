#!/bin/bash
#
# flux-panel 2.0.7-beta 一键安装脚本（改版）
#
# 基于上游 2.0.7-beta 的 panel_install.sh 修改，安装后包含以下改动：
#   - 转发页列表视图（与卡片视图并存）
#   - 转发多选批量删除
# 改动只涉及前端一个文件 vite-frontend/src/pages/forward.tsx，
# 后端、数据库（SQLite）、节点均未改动。
#
# 代码来源：https://github.com/bei8ke/flux-panel 分支 forward-list-batch-207
#
# 一键安装：
#   curl -L https://raw.githubusercontent.com/bei8ke/flux-panel/refs/heads/forward-list-batch-207/panel_install.sh -o panel_install.sh && chmod +x panel_install.sh && ./panel_install.sh
#
# 注意：不要用上游官方的一键脚本，那个装的是原版，没有列表视图与批量删除。
# 更新面板时也不要执行 docker compose pull，会把前端刷回官方镜像。
#
set -euo pipefail

# 解决 macOS 下 tr 可能出现的非法字节序列问题
export LANG=en_US.UTF-8
export LC_ALL=C

# 需要 root 或 sudo
if [[ $EUID -ne 0 ]]; then
  SUDO_CMD="sudo"
else
  SUDO_CMD=""
fi

# 本分支配置
BRANCH="forward-list-batch-207"
REPO_URL="https://github.com/bei8ke/flux-panel.git"
SRC_DIR="flux-panel-207-src"
FRONTEND_IMAGE="flux-frontend-207:list-batch"
OFFICIAL_FRONTEND_IMAGE="bqlpfy/vite-frontend:2.0.7-beta"
BACKEND_IMAGE="bqlpfy/springboot-backend:2.0.7-beta"

# 全局下载地址配置（全部来自本分支，不走上游）
DOCKER_COMPOSEV4_URL="https://raw.githubusercontent.com/bei8ke/flux-panel/refs/heads/forward-list-batch-207/docker-compose-v4.yml"
DOCKER_COMPOSEV6_URL="https://raw.githubusercontent.com/bei8ke/flux-panel/refs/heads/forward-list-batch-207/docker-compose-v6.yml"

COUNTRY=$(curl -s --max-time 5 https://ipinfo.io/country 2>/dev/null || echo "")
if [ "$COUNTRY" = "CN" ]; then
    # 拼接 URL
    DOCKER_COMPOSEV4_URL="https://ghfast.top/${DOCKER_COMPOSEV4_URL}"
    DOCKER_COMPOSEV6_URL="https://ghfast.top/${DOCKER_COMPOSEV6_URL}"
fi



# 用 apt 安装缺失的软件包（仅 Debian/Ubuntu）
apt_install() {
  if ! command -v apt-get &>/dev/null; then
    echo "❌ 未找到 apt-get，无法自动安装 $1，请手动安装后重试"
    return 1
  fi
  $SUDO_CMD apt-get update -qq
  $SUDO_CMD apt-get install -y "$1"
}

# 确保 curl 可用
ensure_curl() {
  if command -v curl &>/dev/null; then
    return 0
  fi
  echo "🔧 未检测到 curl，正在安装..."
  apt_install curl
}

# 确保 git 可用
ensure_git() {
  if command -v git &>/dev/null; then
    return 0
  fi
  echo "🔧 未检测到 git，正在安装..."
  apt_install git
}

# 确保 Docker 可用，未安装时用官方脚本安装
ensure_docker() {
  if command -v docker &>/dev/null && docker compose version &>/dev/null; then
    return 0
  fi
  if command -v docker &>/dev/null; then
    echo "❌ 检测到 docker，但不支持 'docker compose' 命令，请更新 Docker 后重试"
    exit 1
  fi
  echo "🔧 未检测到 Docker，正在用官方脚本安装（需要几分钟）..."
  ensure_curl
  curl -fsSL https://get.docker.com | $SUDO_CMD sh
  if ! docker compose version &>/dev/null; then
    echo "❌ Docker 安装后仍无法使用 'docker compose'，请手动检查"
    exit 1
  fi
  echo "✅ Docker 安装完成"
}

# 根据IPv6支持情况选择docker-compose URL
get_docker_compose_url() {
  if check_ipv6_support > /dev/null 2>&1; then
    echo "$DOCKER_COMPOSEV6_URL"
  else
    echo "$DOCKER_COMPOSEV4_URL"
  fi
}

# 检查 docker-compose 或 docker compose 命令
check_docker() {
  if command -v docker-compose &> /dev/null; then
    DOCKER_CMD="docker-compose"
  elif command -v docker &> /dev/null; then
    if docker compose version &> /dev/null; then
      DOCKER_CMD="docker compose"
    else
      echo "错误：检测到 docker，但不支持 'docker compose' 命令。请安装 docker-compose 或更新 docker 版本。"
      exit 1
    fi
  else
    echo "错误：未检测到 docker 或 docker-compose 命令。请先安装 Docker。"
    exit 1
  fi
  echo "检测到 Docker 命令：$DOCKER_CMD"
}

# 检测系统是否支持 IPv6
check_ipv6_support() {
  echo "🔍 检测 IPv6 支持..."

  # 检查是否有 IPv6 地址（排除 link-local 地址）
  if ip -6 addr show | grep -v "scope link" | grep -q "inet6"; then
    echo "✅ 检测到系统支持 IPv6"
    return 0
  elif ifconfig 2>/dev/null | grep -v "fe80:" | grep -q "inet6"; then
    echo "✅ 检测到系统支持 IPv6"
    return 0
  else
    echo "⚠️ 未检测到 IPv6 支持"
    return 1
  fi
}



# 配置 Docker 启用 IPv6
configure_docker_ipv6() {
  echo "🔧 配置 Docker IPv6 支持..."

  # 检查操作系统类型
  OS_TYPE=$(uname -s)

  if [[ "$OS_TYPE" == "Darwin" ]]; then
    # macOS 上 Docker Desktop 已默认支持 IPv6
    echo "✅ macOS Docker Desktop 默认支持 IPv6"
    return 0
  fi

  # Docker daemon 配置文件路径
  DOCKER_CONFIG="/etc/docker/daemon.json"

  # 检查 Docker 配置文件
  if [ -f "$DOCKER_CONFIG" ]; then
    # 检查是否已经配置了 IPv6
    if grep -q '"ipv6"' "$DOCKER_CONFIG"; then
      echo "✅ Docker 已配置 IPv6 支持"
    else
      echo "📝 更新 Docker 配置以启用 IPv6..."
      # 备份原配置
      $SUDO_CMD cp "$DOCKER_CONFIG" "${DOCKER_CONFIG}.backup"

      # 使用 jq 或 sed 添加 IPv6 配置
      if command -v jq &> /dev/null; then
        $SUDO_CMD jq '. + {"ipv6": true, "fixed-cidr-v6": "fd00::/80"}' "$DOCKER_CONFIG" > /tmp/daemon.json && $SUDO_CMD mv /tmp/daemon.json "$DOCKER_CONFIG"
      else
        # 如果没有 jq，使用 sed
        $SUDO_CMD sed -i 's/^{$/{\n  "ipv6": true,\n  "fixed-cidr-v6": "fd00::\/80",/' "$DOCKER_CONFIG"
      fi

      echo "🔄 重启 Docker 服务..."
      if command -v systemctl &> /dev/null; then
        $SUDO_CMD systemctl restart docker
      elif command -v service &> /dev/null; then
        $SUDO_CMD service docker restart
      else
        echo "⚠️ 请手动重启 Docker 服务"
      fi
      sleep 5
    fi
  else
    # 创建新的配置文件
    echo "📝 创建 Docker 配置文件..."
    $SUDO_CMD mkdir -p /etc/docker
    echo '{
  "ipv6": true,
  "fixed-cidr-v6": "fd00::/80"
}' | $SUDO_CMD tee "$DOCKER_CONFIG" > /dev/null

    echo "🔄 重启 Docker 服务..."
    if command -v systemctl &> /dev/null; then
      $SUDO_CMD systemctl restart docker
    elif command -v service &> /dev/null; then
      $SUDO_CMD service docker restart
    else
      echo "⚠️ 请手动重启 Docker 服务"
    fi
    sleep 5
  fi
}

# 显示菜单
show_menu() {
  echo "==============================================="
  echo "   面板管理脚本（2.0.7-beta 改版）"
  echo "   转发列表视图 + 批量删除"
  echo "==============================================="
  echo "请选择操作："
  echo "1. 安装面板"
  echo "2. 更新面板"
  echo "3. 卸载面板"
  echo "4. 导出备份"
  echo "5. 退出"
  echo "==============================================="
}

generate_random() {
  LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c16
}

# 删除脚本自身
delete_self() {
  echo ""
  echo "🗑️ 操作已完成，正在清理脚本文件..."
  SCRIPT_PATH="$(readlink -f "$0" 2>/dev/null || realpath "$0" 2>/dev/null || echo "$0")"
  sleep 1
  rm -f "$SCRIPT_PATH" && echo "✅ 脚本文件已删除" || echo "❌ 删除脚本文件失败"
}



# 获取用户输入的配置参数
get_config_params() {
  echo "🔧 请输入配置参数："

  read -p "前端端口（默认 6366）: " FRONTEND_PORT
  FRONTEND_PORT=${FRONTEND_PORT:-6366}

  read -p "后端端口（默认 6365）: " BACKEND_PORT
  BACKEND_PORT=${BACKEND_PORT:-6365}

  # 生成 JWT 密钥
  if command -v openssl &>/dev/null; then
    JWT_SECRET=$(openssl rand -hex 16)
  else
    JWT_SECRET="$(generate_random)$(generate_random)"
  fi
}

# 备份已有文件（存在时复制一份带时间戳的副本）
backup_file() {
  if [[ -f "$1" ]]; then
    local bak="$1.bak-$(date +%Y%m%d%H%M%S)"
    cp "$1" "$bak"
    echo "📦 已备份 $1 -> $bak"
  fi
}

# 从 .env 读取端口（更新流程用）
load_env_ports() {
  FRONTEND_PORT=$(grep "^FRONTEND_PORT=" .env | cut -d'=' -f2 2>/dev/null || true)
  BACKEND_PORT=$(grep "^BACKEND_PORT=" .env | cut -d'=' -f2 2>/dev/null || true)
  FRONTEND_PORT=${FRONTEND_PORT:-6366}
  BACKEND_PORT=${BACKEND_PORT:-6365}
}

# 拉取或更新本分支源码（只用于构建前端镜像）
clone_or_update_source() {
  if [[ -d "$SRC_DIR" && ! -d "$SRC_DIR/.git" ]]; then
    mv "$SRC_DIR" "$SRC_DIR.old-$(date +%Y%m%d%H%M%S)"
    echo "⚠️ $SRC_DIR 不是代码仓库，已移走，重新克隆"
  fi
  if [[ -d "$SRC_DIR/.git" ]]; then
    echo "🔄 更新本地源码（分支 $BRANCH）..."
    (cd "$SRC_DIR" && git fetch origin "$BRANCH" && git checkout "$BRANCH" && git reset --hard "origin/$BRANCH")
  else
    echo "🔽 克隆面板源码（分支 $BRANCH）..."
    if git clone -b "$BRANCH" "$REPO_URL" "$SRC_DIR" 2>/dev/null; then
      :
    elif [[ "$COUNTRY" = "CN" ]]; then
      echo "⚠️ 直连克隆失败，尝试国内镜像..."
      git clone -b "$BRANCH" "https://ghfast.top/${REPO_URL}" "$SRC_DIR"
    else
      echo "❌ 克隆源码失败，请检查网络后重试"
      return 1
    fi
  fi
  echo "✅ 源码就绪：$SRC_DIR"
}

# 构建前端镜像（包含列表视图与批量删除）
build_frontend_image() {
  echo "🔨 构建前端镜像 $FRONTEND_IMAGE（需要几分钟，请耐心等待）..."
  docker build -t "$FRONTEND_IMAGE" "$SRC_DIR/vite-frontend"
  echo "✅ 前端镜像构建完成"
}

# 把 compose 里的前端镜像换成自建镜像
swap_frontend_image() {
  if grep -q "image: $OFFICIAL_FRONTEND_IMAGE" docker-compose.yml; then
    sed -i "s|image: $OFFICIAL_FRONTEND_IMAGE|image: $FRONTEND_IMAGE|" docker-compose.yml
    echo "✅ 前端镜像已切换为自建镜像 $FRONTEND_IMAGE"
  elif grep -q "image: $FRONTEND_IMAGE" docker-compose.yml; then
    echo "✅ 前端镜像已是自建镜像 $FRONTEND_IMAGE"
  else
    echo "❌ docker-compose.yml 中未找到前端镜像行，请检查文件"
    return 1
  fi
}

# 等待后端容器健康（最多 90 秒）
wait_backend_healthy() {
  echo "🔍 检查后端服务状态..."
  local i BACKEND_HEALTH=""
  for i in {1..90}; do
    if docker ps --format "{{.Names}}" | grep -q "^springboot-backend$"; then
      BACKEND_HEALTH=$(docker inspect -f '{{.State.Health.Status}}' springboot-backend 2>/dev/null || echo "unknown")
      if [[ "$BACKEND_HEALTH" == "healthy" ]]; then
        echo "✅ 后端服务健康检查通过"
        return 0
      elif [[ "$BACKEND_HEALTH" == "unhealthy" ]]; then
        echo "⚠️ 后端健康状态：$BACKEND_HEALTH"
      fi
    else
      BACKEND_HEALTH="not_running"
    fi
    if [ $((i % 15)) -eq 1 ]; then
      echo "⏳ 等待后端服务启动... ($i/90) 状态：${BACKEND_HEALTH:-unknown}"
    fi
    sleep 1
  done
  echo "❌ 后端服务启动超时（90秒）"
  echo "🔍 当前状态：$(docker inspect -f '{{.State.Health.Status}}' springboot-backend 2>/dev/null || echo '容器不存在')"
  return 1
}

# 验证安装结果：后端接口 + 前端包里是否包含新功能
verify_install() {
  echo "🔍 验证安装..."
  local flow="" code="" rows="" has_batch=""
  flow=$(curl -s --max-time 10 "http://127.0.0.1:${BACKEND_PORT}/flow/test" 2>/dev/null || true)
  if [[ "$flow" == "test" ]]; then
    echo "✅ 后端接口正常（/flow/test 返回 test）"
  else
    echo "⚠️ 后端接口验证失败（/flow/test 未返回 test），请检查后端日志：docker logs springboot-backend --tail 50"
  fi
  code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://127.0.0.1:${FRONTEND_PORT}/" 2>/dev/null || true)
  if [[ "$code" == "200" ]]; then
    echo "✅ 前端页面正常（HTTP 200）"
  else
    echo "⚠️ 前端页面验证失败（HTTP ${code:-000}），请检查前端容器：docker compose ps"
  fi
  rows=$(docker exec vite-frontend sh -c 'grep -h -o "renderForwardListRow" /usr/share/nginx/html/assets/*.js | wc -l' 2>/dev/null | tr -d ' ' || true)
  has_batch=$(docker exec vite-frontend sh -c 'grep -o "批量删除" /usr/share/nginx/html/assets/*.js | head -1' 2>/dev/null || true)
  if [[ "${rows:-0}" -ge 2 && -n "$has_batch" ]]; then
    echo "✅ 前端包已包含列表视图与批量删除（renderForwardListRow 出现 $rows 次）"
  else
    echo "⚠️ 前端包未检测到新功能（renderForwardListRow 出现 ${rows:-0} 次），可能仍是官方镜像，请检查前端镜像是否为 $FRONTEND_IMAGE"
  fi
}

# 打印访问信息
print_summary() {
  local server_ip=""
  server_ip=$(curl -s --max-time 5 https://ipinfo.io/ip 2>/dev/null || true)
  [[ -z "$server_ip" ]] && server_ip="服务器IP"
  echo ""
  echo "🎉 部署完成"
  echo "🌐 访问地址: http://$server_ip:$FRONTEND_PORT"
  echo "💡 默认管理员账号: admin_user / admin_user"
  echo "⚠️  登录后请立即修改默认密码！"
  echo "✨ 本版本包含：转发列表视图 + 批量删除"
}

# 安装功能
install_panel() {
  echo "🚀 开始安装面板（2.0.7-beta 改版：转发列表视图 + 批量删除）..."
  ensure_docker
  check_docker
  ensure_git
  get_config_params

  backup_file docker-compose.yml
  backup_file .env

  if docker volume ls -q 2>/dev/null | grep -qx "sqlite_data"; then
    echo "ℹ️ 检测到已有数据卷 sqlite_data，安装将保留原有面板数据"
  fi

  echo "🔽 下载配置文件..."
  DOCKER_COMPOSE_URL=$(get_docker_compose_url)
  echo "📡 选择配置文件：$(basename "$DOCKER_COMPOSE_URL")"
  echo "📦 后端镜像：$BACKEND_IMAGE（官方预构建，将自动拉取）"
  curl -L -o docker-compose.yml "$DOCKER_COMPOSE_URL"
  echo "✅ 文件准备完成"

  # 自动检测并配置 IPv6 支持
  if check_ipv6_support; then
    echo "🚀 系统支持 IPv6，自动启用 IPv6 配置..."
    configure_docker_ipv6
  fi

  cat > .env <<EOF
JWT_SECRET=$JWT_SECRET
FRONTEND_PORT=$FRONTEND_PORT
BACKEND_PORT=$BACKEND_PORT
EOF

  clone_or_update_source
  build_frontend_image
  swap_frontend_image

  echo "🚀 启动 docker 服务..."
  $DOCKER_CMD up -d

  wait_backend_healthy
  verify_install
  print_summary
}

# 更新功能：只更新前端，后端与数据库不动，绝不拉取官方前端镜像
update_panel() {
  echo "🔄 开始更新面板（仅更新前端，后端与数据库不动）..."
  ensure_docker
  check_docker
  ensure_git

  if [[ ! -f "docker-compose.yml" || ! -f ".env" ]]; then
    echo "❌ 未找到 docker-compose.yml 或 .env，请先执行安装（选项 1）"
    return 1
  fi
  load_env_ports

  backup_file docker-compose.yml
  backup_file .env

  clone_or_update_source
  build_frontend_image
  swap_frontend_image

  echo "🚀 仅重启前端容器（后端与数据库不动，转发不受影响）..."
  $DOCKER_CMD up -d frontend

  wait_backend_healthy
  verify_install
  echo ""
  echo "✅ 更新完成"
  print_summary
}

# 卸载功能：默认保留数据库数据卷，删除前会单独确认
uninstall_panel() {
  echo "🗑️ 开始卸载面板..."
  ensure_curl
  check_docker

  if [[ ! -f "docker-compose.yml" ]]; then
    echo "⚠️ 未找到 docker-compose.yml 文件，正在下载以完成卸载..."
    DOCKER_COMPOSE_URL=$(get_docker_compose_url)
    echo "📡 选择配置文件：$(basename "$DOCKER_COMPOSE_URL")"
    curl -L -o docker-compose.yml "$DOCKER_COMPOSE_URL"
    echo "✅ docker-compose.yml 下载完成"
  fi

  read -p "确认卸载面板吗？此操作将停止并删除所有容器 (y/N): " confirm
  if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    echo "❌ 取消卸载"
    return 0
  fi

  read -p "是否同时删除数据库数据卷 sqlite_data？删除后所有面板数据（用户/节点/隧道/转发）将丢失 (y/N): " del_data
  if [[ "$del_data" == "y" || "$del_data" == "Y" ]]; then
    echo "🛑 停止并删除容器、镜像、数据卷..."
    $DOCKER_CMD down --rmi all --volumes --remove-orphans
  else
    echo "🛑 停止并删除容器、镜像（保留数据库数据卷）..."
    $DOCKER_CMD down --rmi all --remove-orphans
    echo "ℹ️ 数据卷 sqlite_data 已保留，重装后原有数据仍在"
  fi

  echo "🧹 删除配置文件..."
  rm -f docker-compose.yml .env
  echo "ℹ️ 源码目录 $SRC_DIR 已保留，如不需要请手动删除"
  echo "✅ 卸载完成"
}

# 导出备份（SQLite 数据库 + 配置文件）
backup_panel() {
  echo "📄 开始导出备份..."
  ensure_docker
  check_docker

  local ts backup_file db_path mountpoint
  ts=$(date +%Y%m%d_%H%M%S)
  backup_file="gost-backup-${ts}.db"

  # 通过数据卷找到数据库文件
  db_path=""
  mountpoint=$(docker volume inspect sqlite_data --format '{{.Mountpoint}}' 2>/dev/null || true)
  if [[ -n "$mountpoint" && -f "$mountpoint/gost.db" ]]; then
    db_path="$mountpoint/gost.db"
  elif [[ -f "/var/lib/docker/volumes/sqlite_data/_data/gost.db" ]]; then
    db_path="/var/lib/docker/volumes/sqlite_data/_data/gost.db"
  fi
  if [[ -z "$db_path" ]]; then
    echo "❌ 未找到数据库文件（面板可能未安装或未启动过）"
    return 1
  fi
  if ! command -v python3 &>/dev/null; then
    echo "❌ 未找到 python3，无法备份 SQLite 数据库"
    return 1
  fi

  echo "📝 备份数据库到 $backup_file ..."
  python3 - "$db_path" "$backup_file" <<'PYEOF'
import sqlite3, sys
src = sqlite3.connect('file:' + sys.argv[1] + '?mode=ro', uri=True)
dst = sqlite3.connect(sys.argv[2])
src.backup(dst)
print('backup ok')
PYEOF

  echo "📁 数据库备份：$(pwd)/$backup_file"
  if [[ -f docker-compose.yml ]]; then
    cp docker-compose.yml "docker-compose.yml.bak-${ts}"
    echo "📁 配置备份：docker-compose.yml.bak-${ts}"
  fi
  if [[ -f .env ]]; then
    cp .env ".env.bak-${ts}"
    echo "📁 配置备份：.env.bak-${ts}"
  fi

  # 核对数量
  python3 - "$backup_file" <<'PYEOF'
import sqlite3, sys
c = sqlite3.connect('file:' + sys.argv[1] + '?mode=ro', uri=True)
try:
    print({t: c.execute(f'SELECT COUNT(*) FROM {t}').fetchone()[0] for t in ['user', 'node', 'tunnel', 'forward']})
except Exception as e:
    print('核对数量失败：', e)
PYEOF
  echo "✅ 备份完成"
}

# 主逻辑
main() {
  ensure_curl
  # curl 刚装好时重新检测国家（用于国内镜像）
  if [[ -z "${COUNTRY:-}" ]]; then
    COUNTRY=$(curl -s --max-time 5 https://ipinfo.io/country 2>/dev/null || echo "")
    if [ "$COUNTRY" = "CN" ]; then
      DOCKER_COMPOSEV4_URL="https://ghfast.top/${DOCKER_COMPOSEV4_URL}"
      DOCKER_COMPOSEV6_URL="https://ghfast.top/${DOCKER_COMPOSEV6_URL}"
    fi
  fi

  # 显示交互式菜单
  while true; do
    show_menu
    read -p "请输入选项 (1-5): " choice

    case $choice in
      1)
        install_panel
        delete_self
        exit 0
        ;;
      2)
        update_panel
        delete_self
        exit 0
        ;;
      3)
        uninstall_panel
        delete_self
        exit 0
        ;;
      4)
        backup_panel
        delete_self
        exit 0
        ;;
      5)
        echo "👋 退出脚本"
        delete_self
        exit 0
        ;;
      *)
        echo "❌ 无效选项，请输入 1-5"
        echo ""
        ;;
    esac
  done
}

# 执行主函数
main
