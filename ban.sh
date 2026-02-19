#!/bin/bash

# ==========================================
# Proxmox VE Fail2ban 生产环境交互式管理脚本
# ==========================================

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 确保以 root 权限运行
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}错误: 请使用 root 权限运行此脚本。${NC}"
  exit 1
fi

# 按任意键继续
pause() {
    read -n 1 -s -r -p "按任意键返回主菜单..."
    echo ""
}

# 1. 安装与配置 Fail2ban
install_fail2ban() {
    echo -e "${BLUE}=== 开始安装 Fail2ban ===${NC}"
    
    # 检查是否已安装
    if command -v fail2ban-client &> /dev/null; then
        echo -e "${YELLOW}Fail2ban 已经安装。如果需要重新配置，请先卸载。${NC}"
        pause
        return
    fi

    # 询问白名单 IP
    echo -e "${YELLOW}为了防止误封，建议添加你的管理节点/跳板机 IP 到白名单。${NC}"
    read -p "请输入白名单 IP (多个 IP 用空格分隔，直接回车则仅放行本机 127.0.0.1): " whitelist_ips
    if [ -z "$whitelist_ips" ]; then
        whitelist_ips="127.0.0.1/8 ::1"
    else
        whitelist_ips="127.0.0.1/8 ::1 $whitelist_ips"
    fi

    echo -e "${GREEN}正在更新软件源并安装 Fail2ban...${NC}"
    apt-get update -qq
    apt-get install -y fail2ban

    # 创建 Proxmox 过滤器
    echo -e "${GREEN}配置 Proxmox 8006 端口安全规则...${NC}"
    cat << 'EOF' > /etc/fail2ban/filter.d/proxmox.conf
[Definition]
failregex = pvedaemon\[.*authentication failure; rhost=<HOST> user=.* msg=.*
ignoreregex =
EOF

    # 创建主配置文件
    echo -e "${GREEN}生成 jail.local 配置文件...${NC}"
    cat << EOF > /etc/fail2ban/jail.local
[DEFAULT]
ignoreip = $whitelist_ips
bantime  = 30m
findtime = 10m
maxretry = 3
banaction = iptables-multiport
banaction_allports = iptables-allports

[sshd]
enabled = true
port    = 22
backend = systemd

[proxmox]
enabled = true
port    = 8006
filter  = proxmox
backend = systemd
journalmatch = _SYSTEMD_UNIT=pvedaemon.service

[recidive]
enabled   = true
filter    = recidive
logpath   = /var/log/fail2ban.log
banaction = %(banaction_allports)s
bantime   = -1
findtime  = 1d
maxretry  = 2
EOF

    # 启动服务
    systemctl enable fail2ban
    systemctl restart fail2ban

    # 验证状态
    if systemctl is-active --quiet fail2ban; then
        echo -e "${GREEN}Fail2ban 安装并启动成功！保护规则已生效。${NC}"
        echo -e "当前白名单包含: ${BLUE}$whitelist_ips${NC}"
    else
        echo -e "${RED}Fail2ban 启动失败，请检查系统日志。${NC}"
    fi
    pause
}

# 2. 查询所有被封 IP
query_banned_ips() {
    echo -e "${BLUE}=== 当前被封禁的 IP 列表 ===${NC}"
    if ! command -v fail2ban-client &> /dev/null; then
        echo -e "${RED}错误: Fail2ban 未安装。${NC}"
        pause
        return
    fi

    # 获取所有启用的 jail
    JAILS=$(fail2ban-client status | grep "Jail list:" | sed -E 's/^[^:]+:[ \t]+//' | sed 's/,//g')
    
    if [ -z "$JAILS" ]; then
        echo -e "${YELLOW}当前没有启用的保护规则。${NC}"
    else
        for JAIL in $JAILS; do
            echo -e "\n${YELLOW}规则组 [${JAIL}] 的封禁情况:${NC}"
            fail2ban-client status "$JAIL" | grep -E "Status for the jail|Filter|Actions" -v
        done
    fi
    echo ""
    pause
}

# 3. 解封指定的 IP
unban_ip() {
    echo -e "${BLUE}=== 解封指定 IP ===${NC}"
    if ! command -v fail2ban-client &> /dev/null; then
        echo -e "${RED}错误: Fail2ban 未安装。${NC}"
        pause
        return
    fi

    read -p "请输入需要解封的 IP 地址: " target_ip
    if [ -z "$target_ip" ]; then
        echo -e "${RED}输入为空，取消操作。${NC}"
        pause
        return
    fi

    JAILS=$(fail2ban-client status | grep "Jail list:" | sed -E 's/^[^:]+:[ \t]+//' | sed 's/,//g')
    unban_success=0

    for JAIL in $JAILS; do
        # 尝试在每个 jail 中解封该 IP
        result=$(fail2ban-client set "$JAIL" unbanip "$target_ip" 2>/dev/null)
        if [ "$result" == "1" ]; then
            echo -e "${GREEN}成功从规则组 [$JAIL] 中解封 IP: $target_ip${NC}"
            unban_success=1
        fi
    done

    if [ "$unban_success" -eq 0 ]; then
        echo -e "${YELLOW}未在任何封禁列表中找到 IP: $target_ip (或者该 IP 格式不正确)。${NC}"
    fi
    pause
}

# 4. 卸载 Fail2ban
uninstall_fail2ban() {
    echo -e "${RED}=== 警告: 准备完全卸载 Fail2ban ===${NC}"
    read -p "确定要完全卸载 Fail2ban 并清除所有配置吗？(y/N): " confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        echo -e "${YELLOW}正在停止服务并清理防火墙规则...${NC}"
        systemctl stop fail2ban
        
        echo -e "${YELLOW}正在卸载软件包并清理残留文件...${NC}"
        apt-get purge -y fail2ban
        apt-get autoremove -y
        
        # 删除配置文件和日志
        rm -rf /etc/fail2ban
        rm -f /var/log/fail2ban.log
        
        echo -e "${GREEN}Fail2ban 已完全卸载。${NC}"
    else
        echo -e "${BLUE}已取消卸载操作。${NC}"
    fi
    pause
}

# 主菜单循环
while true; do
    clear
    echo -e "${BLUE}=====================================${NC}"
    echo -e "${GREEN}   Proxmox VE 安全防护 (Fail2ban)${NC}"
    echo -e "${BLUE}=====================================${NC}"
    echo -e " ${YELLOW}1.${NC} 安装并配置防护策略 (22+8006端口)"
    echo -e " ${YELLOW}2.${NC} 查询所有被封禁的 IP"
    echo -e " ${YELLOW}3.${NC} 解封指定 IP"
    echo -e " ${YELLOW}4.${NC} 完全卸载 Fail2ban"
    echo -e " ${YELLOW}0.${NC} 退出"
    echo -e "${BLUE}=====================================${NC}"
    read -p "请输入对应数字并回车 [0-4]: " choice

    case $choice in
        1) install_fail2ban ;;
        2) query_banned_ips ;;
        3) unban_ip ;;
        4) uninstall_fail2ban ;;
        0) echo -e "${GREEN}退出脚本，再见！${NC}"; exit 0 ;;
        *) echo -e "${RED}无效选项，请重新输入。${NC}"; sleep 1 ;;
    esac
done
