#!/bin/bash
export LANG=en_US.UTF-8
sred='\033[5;31m'
red='\033[0;31m'
green='\033[0;32m'
yellow='\033[0;33m'
blue='\033[0;36m'
bblue='\033[0;34m'
plain='\033[0m'
red(){ echo -e "\033[31m\033[01m$1\033[0m";}
green(){ echo -e "\033[32m\033[01m$1\033[0m";}
yellow(){ echo -e "\033[33m\033[01m$1\033[0m";}
blue(){ echo -e "\033[36m\033[01m$1\033[0m";}
white(){ echo -e "\033[37m\033[01m$1\033[0m";}
readp(){ read -p "$(yellow "$1")" $2;}
[[ $EUID -ne 0 ]] && yellow "请以root模式运行脚本" && exit
stty erase $'\b' 2>/dev/null || stty erase '^H' 2>/dev/null
cd /root 2>/dev/null || cd /
#[[ -e /etc/hosts ]] && grep -qE '^ *172.65.251.78 gitlab.com' /etc/hosts || echo -e '\n172.65.251.78 gitlab.com' >> /etc/hosts
if [[ -f /etc/redhat-release ]]; then
release="Centos"
elif cat /etc/issue | grep -q -E -i "alpine"; then
release="alpine"
elif cat /etc/issue | grep -q -E -i "debian"; then
release="Debian"
elif cat /etc/issue | grep -q -E -i "ubuntu"; then
release="Ubuntu"
elif cat /etc/issue | grep -q -E -i "centos|red hat|redhat"; then
release="Centos"
elif cat /proc/version | grep -q -E -i "debian"; then
release="Debian"
elif cat /proc/version | grep -q -E -i "ubuntu"; then
release="Ubuntu"
elif cat /proc/version | grep -q -E -i "centos|red hat|redhat"; then
release="Centos"
else 
red "不支持当前的系统，请选择使用Ubuntu,Debian,Centos系统。" && exit
fi
vsid=$(grep -i version_id /etc/os-release | cut -d \" -f2 | cut -d . -f1)
op=$(cat /etc/redhat-release 2>/dev/null || cat /etc/os-release 2>/dev/null | grep -i pretty_name | cut -d \" -f2)
#if [[ $(echo "$op" | grep -i -E "arch|alpine") ]]; then
if [[ $(echo "$op" | grep -i -E "arch") ]]; then
red "脚本不支持当前的 $op 系统，请选择使用Ubuntu,Debian,Centos系统。" && exit
fi
version=$(uname -r | cut -d "-" -f1)
[[ -z $(systemd-detect-virt 2>/dev/null) ]] && vi=$(virt-what 2>/dev/null) || vi=$(systemd-detect-virt 2>/dev/null)
case $(uname -m) in
aarch64) cpu=arm64;;
x86_64) cpu=amd64;;
*) red "目前脚本不支持$(uname -m)架构" && exit;;
esac

if [[ -n $(sysctl net.ipv4.tcp_congestion_control 2>/dev/null | awk -F ' ' '{print $3}') ]]; then
bbr=`sysctl net.ipv4.tcp_congestion_control | awk -F ' ' '{print $3}'`
elif [[ -n $(ping 10.0.0.2 -c 2 | grep ttl) ]]; then
bbr="Openvz版bbr-plus"
else
bbr="Openvz/Lxc"
fi

if [ ! -f pxd_update ]; then
green "首次安装pxd脚本必要的依赖……"
if [[ x"${release}" == x"alpine" ]]; then
apk update
apk add bash python3 xxd wget curl tar jq iptables tzdata openssl busybox-extras expect git socat iproute2 coreutils util-linux 
apk add virt-what
else
if [[ $release = Centos && ${vsid} =~ 8 ]]; then
cd /etc/yum.repos.d/ && mkdir backup && mv *repo backup/ 
curl -o /etc/yum.repos.d/CentOS-Base.repo http://mirrors.aliyun.com/repo/Centos-8.repo
sed -i -e "s|mirrors.cloud.aliyuncs.com|mirrors.aliyun.com|g " /etc/yum.repos.d/CentOS-*
sed -i -e "s|releasever|releasever-stream|g" /etc/yum.repos.d/CentOS-*
yum clean all && yum makecache
cd
fi

if [ -x "$(command -v apt-get)" ]; then
apt update -y
apt install jq tzdata socat cron busybox iptables-persistent coreutils util-linux -y
elif [ -x "$(command -v yum)" ]; then
yum update -y && yum install epel-release -y
yum install jq tzdata busybox socat coreutils util-linux -y
elif [ -x "$(command -v dnf)" ]; then
dnf update -y
dnf install jq tzdata busybox socat coreutils util-linux -y
fi
if [ -x "$(command -v yum)" ] || [ -x "$(command -v dnf)" ]; then
if ! command -v "cronie" &> /dev/null; then
if [ -x "$(command -v yum)" ]; then
yum install -y cronie
elif [ -x "$(command -v dnf)" ]; then
dnf install -y cronie
fi
fi
fi

packages=("curl" "openssl" "tar" "expect" "xxd" "python3" "wget" "git")
inspackages=("curl" "openssl" "tar" "expect" "xxd" "python3" "wget" "git")
for i in "${!packages[@]}"; do
package="${packages[$i]}"
inspackage="${inspackages[$i]}"
if ! command -v "$package" &> /dev/null; then
if [ -x "$(command -v apt-get)" ]; then
apt-get install -y "$inspackage"
elif [ -x "$(command -v yum)" ]; then
yum install -y "$inspackage"
elif [ -x "$(command -v dnf)" ]; then
dnf install -y "$inspackage"
fi
fi
done
fi
touch pxd_update
fi

if [[ $vi = openvz ]]; then
TUN=$(cat /dev/net/tun 2>&1)
if [[ ! $TUN =~ 'in bad state' ]] && [[ ! $TUN =~ '处于错误状态' ]] && [[ ! $TUN =~ 'Die Dateizugriffsnummer ist in schlechter Verfassung' ]]; then 
red "检测到未开启TUN，现尝试添加TUN支持" && sleep 4
cd /dev && mkdir net && mknod net/tun c 10 200 && chmod 0666 net/tun
TUN=$(cat /dev/net/tun 2>&1)
if [[ ! $TUN =~ 'in bad state' ]] && [[ ! $TUN =~ '处于错误状态' ]] && [[ ! $TUN =~ 'Die Dateizugriffsnummer ist in schlechter Verfassung' ]]; then 
green "添加TUN支持失败，建议与VPS厂商沟通或后台设置开启" && exit
else
echo '#!/bin/bash' > /root/tun.sh && echo 'cd /dev && mkdir net && mknod net/tun c 10 200 && chmod 0666 net/tun' >> /root/tun.sh && chmod +x /root/tun.sh
grep -qE "^ *@reboot root bash /root/tun.sh >/dev/null 2>&1" /etc/crontab || echo "@reboot root bash /root/tun.sh >/dev/null 2>&1" >> /etc/crontab
green "TUN守护功能已启动"
fi
fi
fi
argopid(){
ym=$(cat /usr/local/pxd/pxdargoympid.log 2>/dev/null)
ls=$(cat /usr/local/pxd/pxdargopid.log 2>/dev/null)
}
v4v6(){
v4=$(curl -s4m5 icanhazip.com -k)
v6=$(curl -s6m5 icanhazip.com -k)
#v4dq=$(curl -s4m5 -k https://myip.ipip.net | awk -F'来自于：' '{print $2}' 2>/dev/null)
v4dq=$(curl -s4m5 -k https://ip.fm | sed -n 's/.*Location: //p' 2>/dev/null)
v6dq=$(curl -s6m5 -k https://ip.fm | sed -n 's/.*Location: //p' 2>/dev/null)
}
warpcheck(){
wgcfv6=$(curl -s6m5 https://www.cloudflare.com/cdn-cgi/trace -k | grep warp | cut -d= -f2)
wgcfv4=$(curl -s4m5 https://www.cloudflare.com/cdn-cgi/trace -k | grep warp | cut -d= -f2)
}

v6(){
warpcheck
if [[ ! $wgcfv4 =~ on|plus && ! $wgcfv6 =~ on|plus ]]; then
v4=$(curl -s4m5 icanhazip.com -k)
if [ -z $v4 ]; then
yellow "检测到 纯IPV6 VPS，添加nat64"
echo -e "nameserver 2a00:1098:2b::1\nnameserver 2a00:1098:2c::1" > /etc/resolv.conf
fi
fi
}

pxddb(){
mkdir -p /etc/pxd /etc/x-ui-yg
for ext in "" "-wal" "-shm" "-journal"; do
if [ -f "/etc/x-ui-yg/x-ui-yg.db${ext}" ] && [ ! -L "/etc/x-ui-yg/x-ui-yg.db${ext}" ]; then
if [ -e "/etc/pxd/pxd.db${ext}" ]; then
mv "/etc/pxd/pxd.db${ext}" "/etc/pxd/pxd.db${ext}.bak-$(date +%Y%m%d%H%M%S)"
fi
mv "/etc/x-ui-yg/x-ui-yg.db${ext}" "/etc/pxd/pxd.db${ext}"
fi
ln -sf "/etc/pxd/pxd.db${ext}" "/etc/x-ui-yg/x-ui-yg.db${ext}"
done
}

serinstall(){
green "下载并安装pxd相关组件……"
# 清理旧版 x-ui 服务与快捷命令，避免残留 x-ui 进程（数据库目录保留，面板数据不丢）
systemctl stop x-ui >/dev/null 2>&1
systemctl disable x-ui >/dev/null 2>&1
rm -f /etc/systemd/system/x-ui.service /usr/bin/x-ui
rc-service x-ui stop >/dev/null 2>&1
rc-update del x-ui default >/dev/null 2>&1
rm -f /etc/init.d/x-ui
cd /usr/local/
curl -L -o /usr/local/pxd-linux-${cpu}.tar.gz -# --retry 2 --insecure https://github.com/ytjk/pxd/releases/download/v1.1.1/pxd-linux-${cpu}.tar.gz
mkdir -p /usr/local/pxd
tar zxvf pxd-linux-${cpu}.tar.gz -C /usr/local/pxd --strip-components=1 > /dev/null 2>&1
rm pxd-linux-${cpu}.tar.gz -f
cd /usr/local/pxd
[ -f x-ui ] && mv -f x-ui pxd
if [ -f x-ui.service ]; then
sed -i 's|/usr/local/x-ui/x-ui|/usr/local/pxd/pxd|g; s|/usr/local/x-ui|/usr/local/pxd|g; s|x-ui|pxd|g' x-ui.service
mv -f x-ui.service pxd.service
fi
chmod +x pxd bin/xray-linux-${cpu}
cp -f pxd.service /etc/systemd/system/ >/dev/null 2>&1
pxddb
if [[ x"${release}" != x"alpine" ]]; then
systemctl daemon-reload >/dev/null 2>&1
systemctl enable pxd >/dev/null 2>&1
systemctl start pxd >/dev/null 2>&1
fi
cd
rm /usr/bin/pxd -f
curl -L -o /usr/bin/pxd -# --retry 2 --insecure https://raw.githubusercontent.com/ytjk/pxd/main/install.sh
chmod +x /usr/bin/pxd
if [[ x"${release}" == x"alpine" ]]; then
echo '#!/sbin/openrc-run
name="pxd"
command="/usr/local/pxd/pxd"
directory="/usr/local/${name}"
pidfile="/var/run/${name}.pid"
command_background="yes"
output_log="/var/log/pxd.log"
error_log="/var/log/pxd.log"
depend() {
need networking 
}' > /etc/init.d/pxd
chmod +x /etc/init.d/pxd
rc-update add pxd default
rc-service pxd start
fi
if [[ -f /usr/bin/pxd && -f /usr/local/pxd/bin/xray-linux-${cpu} ]]; then
green "下载成功"
else
red "下载失败，请检测VPS网络是否正常，脚本退出"
if [[ x"${release}" == x"alpine" ]]; then
rc-service pxd stop
rc-update del pxd default
rm /etc/init.d/pxd -f
else
systemctl stop pxd
systemctl disable pxd
rm /etc/systemd/system/pxd.service -f
systemctl daemon-reload
systemctl reset-failed
fi
rm /usr/bin/pxd -f
rm -f /etc/x-ui-yg/x-ui-yg.db /etc/x-ui-yg/x-ui-yg.db-wal /etc/x-ui-yg/x-ui-yg.db-shm /etc/x-ui-yg/x-ui-yg.db-journal
rm /usr/local/pxd/ -rf
rm -rf pxd_update
exit
fi
}

userinstall(){
readp "设置 pxd 登录用户名（回车跳过为随机6位字符）：" username
sleep 1
if [[ -z ${username} ]]; then
username=`date +%s%N |md5sum | cut -c 1-6`
fi
while true; do
if [[ ${username} == *admin* ]]; then
red "不支持包含有 admin 字样的用户名，请重新设置" && readp "设置 pxd 登录用户名（回车跳过为随机6位字符）：" username
else
break
fi
done
sleep 1
green "pxd登录用户名：${username}"
echo
readp "设置 pxd 登录密码（回车跳过为随机6位字符）：" password
sleep 1
if [[ -z ${password} ]]; then
password=`date +%s%N |md5sum | cut -c 1-6`
fi
while true; do
if [[ ${password} == *admin* ]]; then
red "不支持包含有 admin 字样的密码，请重新设置" && readp "设置 pxd 登录密码（回车跳过为随机6位字符）：" password
else
break
fi
done
sleep 1
green "pxd登录密码：${password}"
/usr/local/pxd/pxd setting -username ${username} -password ${password} >/dev/null 2>&1
}

portinstall(){
echo
readp "设置 pxd 登录端口[1-65535]（回车跳过为10000-65535之间的随机端口）：" port
sleep 1
if [[ -z $port ]]; then
port=$(shuf -i 10000-65535 -n 1)
until [[ -z $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") && -z $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] 
do
[[ -n $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") || -n $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] && yellow "\n端口被占用，请重新输入端口" && readp "自定义端口:" port
done
else
until [[ -z $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") && -z $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]]
do
[[ -n $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") || -n $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] && yellow "\n端口被占用，请重新输入端口" && readp "自定义端口:" port
done
fi
sleep 1
/usr/local/pxd/pxd setting -port $port >/dev/null 2>&1
green "pxd登录端口：${port}"
}

pathinstall(){
echo
readp "设置 pxd 登录根路径（回车跳过为随机3位字符）：" path
sleep 1
if [[ -z $path ]]; then
path=`date +%s%N |md5sum | cut -c 1-3`
fi
/usr/local/pxd/pxd setting -webBasePath ${path} >/dev/null 2>&1
green "pxd登录根路径：${path}"
}

certinstall(){
echo
readp "设置 pxd 登录方式（输入y，表示启用https登录方式，开始验证安装证书；回车跳过为继续使用http登录方式）：" cert
if [[ -n $cert ]]; then
if [[ ! -s /root/ygkkkca/cert.crt ]]; then
bash <(curl -Ls https://raw.githubusercontent.com/yonggekkk/acme-yg/main/acme.sh)
fi
if [[ -s /root/ygkkkca/cert.crt ]]; then
webCertFile="/root/ygkkkca/cert.crt"
webKeyFile="/root/ygkkkca/private.key"
/usr/local/pxd/pxd cert -webCert "$webCertFile" -webCertKey "$webKeyFile" > /dev/null 2>&1
echo
green "经检测，已安装了证书，自动开启https登录方式"
else
echo
yellow "经检测，未检测到证书，继续使用http方式登录"
fi
fi
}

showpxdip(){
pxdlogin(){
v4v6
if [[ -z $v4 ]]; then
echo "[$v6]" > /usr/local/pxd/xip
elif [[ -n $v4 && -n $v6 ]]; then
echo "$v4" > /usr/local/pxd/xip
echo "[$v6]" >> /usr/local/pxd/xip
else
echo "$v4" > /usr/local/pxd/xip
fi
}
warpcheck
if [[ ! $wgcfv4 =~ on|plus && ! $wgcfv6 =~ on|plus ]]; then
pxdlogin
else
systemctl stop wg-quick@wgcf >/dev/null 2>&1
kill -15 $(pgrep warp-go) >/dev/null 2>&1 && sleep 2
pxdlogin
systemctl start wg-quick@wgcf >/dev/null 2>&1
systemctl restart warp-go >/dev/null 2>&1
systemctl enable warp-go >/dev/null 2>&1
systemctl start warp-go >/dev/null 2>&1
fi
}

resinstall(){
echo "----------------------------------------------------------------------"
restart
curl -sL https://raw.githubusercontent.com/ytjk/pxd/main/version | awk -F "更新内容" '{print $1}' | head -n 1 > /usr/local/pxd/v
showpxdip
sleep 2
pxdgo
cronpxd
echo "----------------------------------------------------------------------"
blue "pxd $(cat /usr/local/pxd/v 2>/dev/null) 安装成功，自动进入 pxd 显示管理菜单" && sleep 4
echo
show_menu
}

pxdinstall(){
v6
echo "----------------------------------------------------------------------"
serinstall
echo "----------------------------------------------------------------------"
userinstall
portinstall
openyn
pathinstall
certinstall
mkdir -p /root/ygkkkcaz
command -v openssl >/dev/null 2>&1 && openssl ecparam -genkey -name prime256v1 -out /root/ygkkkcaz/private.key >/dev/null 2>&1
command -v openssl >/dev/null 2>&1 && openssl req -new -x509 -days 36500 -key /root/ygkkkcaz/private.key -out /root/ygkkkcaz/cert.crt -subj "/CN=www.bing.com" >/dev/null 2>&1
SHA256=$(openssl x509 -in /root/ygkkkcaz/cert.crt -outform DER | sha256sum | awk '{print $1}')
echo "$SHA256" > /root/ygkkkcaz/SHA256.txt
resinstall
#[[ -e /etc/gai.conf ]] && grep -qE '^ *precedence ::ffff:0:0/96  100' /etc/gai.conf || echo 'precedence ::ffff:0:0/96  100' >> /etc/gai.conf 2>/dev/null
}

update() {
yellow "升级也有可能出意外哦，建议如下："
yellow "一、点击pxd面版中的备份与恢复，下载备份文件"
yellow "二、在 /etc/pxd 路径导出备份文件pxd.db"
readp "确定升级，请按回车(退出请按ctrl+c):" ins
if [[ -z $ins ]]; then
if [[ x"${release}" == x"alpine" ]]; then
rc-service pxd stop
else
systemctl stop pxd
fi
serinstall && sleep 2
restart
pxdgo
cronpxd
curl -sL https://raw.githubusercontent.com/ytjk/pxd/main/version | awk -F "更新内容" '{print $1}' | head -n 1 > /usr/local/pxd/v
green "pxd更新完成" && sleep 2 && pxd
else
red "输入有误" && update
fi
}

uninstall() {
yellow "本次卸载将清除所有数据，建议如下："
yellow "一、点击pxd面版中的备份与恢复，下载备份文件"
yellow "二、在 /etc/pxd 路径导出备份文件pxd.db"
readp "确定卸载，请按回车(退出请按ctrl+c):" ins
if [[ -z $ins ]]; then
if [[ x"${release}" == x"alpine" ]]; then
rc-service pxd stop
rc-update del pxd default
rm /etc/init.d/pxd -f
else
systemctl stop pxd
systemctl disable pxd
rm /etc/systemd/system/pxd.service -f
systemctl daemon-reload
systemctl reset-failed
fi
kill -15 $(cat /usr/local/pxd/pxdargopid.log 2>/dev/null) >/dev/null 2>&1
kill -15 $(cat /usr/local/pxd/pxdargoympid.log 2>/dev/null) >/dev/null 2>&1
kill -15 $(cat /usr/local/pxd/pxdwpphid.log 2>/dev/null) >/dev/null 2>&1
kill -15 $(pgrep -f 'webpxd' 2>/dev/null) >/dev/null 2>&1
rm -rf /root/webpxd /etc/local.d/alpinesub.start /usr/local/pxd/ /etc/x-ui-yg/ /etc/pxd/ /usr/bin/pxd pxd_update ygkkkcaz
systemctl stop x-ui >/dev/null 2>&1
systemctl disable x-ui >/dev/null 2>&1
rm -rf /usr/local/x-ui/ /etc/systemd/system/x-ui.service /usr/bin/x-ui /etc/init.d/x-ui
uncronpxd
command -v iptables-save >/dev/null 2>&1 && iptables-save -t nat > /root/pxd-nat-backup-$(date +%Y%m%d%H%M%S).rules 2>/dev/null
command -v ip6tables-save >/dev/null 2>&1 && ip6tables-save -t nat > /root/pxd-nat6-backup-$(date +%Y%m%d%H%M%S).rules 2>/dev/null
iptables -t nat -F PREROUTING >/dev/null 2>&1
ip6tables -t nat -F PREROUTING >/dev/null 2>&1
netfilter-persistent save >/dev/null 2>&1
if command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1; then
rc-update show default 2>/dev/null | grep -q 'iptables' || rc-update add iptables >/dev/null 2>&1
rc-update show default 2>/dev/null | grep -q 'ip6tables' || rc-update add ip6tables >/dev/null 2>&1
rc-service iptables save >/dev/null 2>&1
rc-service ip6tables save >/dev/null 2>&1
fi
#sed -i '/^precedence ::ffff:0:0\/96  100/d' /etc/gai.conf 2>/dev/null
echo
green "pxd已卸载完成"
echo
blue "欢迎继续使用pxd脚本：bash <(curl -Ls https://raw.githubusercontent.com/ytjk/pxd/main/install.sh)"
exit
else
red "输入有误" && uninstall
fi
}

reset_config() {
/usr/local/pxd/pxd setting -reset
sleep 1 
portinstall
pathinstall
}

stop() {
if [[ x"${release}" == x"alpine" ]]; then
rc-service pxd stop
else
systemctl stop pxd
fi
check_status
if [[ $? == 1 ]]; then
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/gopxd.sh/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "pxd停止成功"
else
red "pxd停止失败，请运行 pxd log 查看日志并反馈" && exit
fi
}

restart() {
yellow "请稍等……"
if [[ x"${release}" == x"alpine" ]]; then
rc-service pxd restart
else
systemctl restart pxd
fi
sleep 2
check_status
if [[ $? == 0 ]]; then
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/gopxd.sh/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
crontab -l 2>/dev/null > /tmp/crontab.tmp
echo "* * * * * /usr/local/pxd/gopxd.sh" >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "pxd重启成功"
else
red "pxd重启失败，请运行 pxd log 查看日志并反馈" && exit
fi
}

show_log() {
if [[ x"${release}" == x"alpine" ]]; then
touch /var/log/pxd.log && tail -f /var/log/pxd.log
else
journalctl -u pxd.service -e --no-pager -f
fi
}

get_char(){
SAVEDSTTY=`stty -g`
stty -echo
stty cbreak
dd if=/dev/tty bs=1 count=1 2> /dev/null
stty -raw
stty echo
stty $SAVEDSTTY
}

back(){
white "------------------------------------------------------------------------------------"
white " 回pxd主菜单，请按任意键"
white " 退出脚本，请按Ctrl+C"
get_char && show_menu
}

acme() {
bash <(curl -Ls https://raw.githubusercontent.com/yonggekkk/acme-yg/main/acme.sh)
back
}

bbr() {
bash <(curl -Ls https://raw.githubusercontent.com/teddysun/across/master/bbr.sh)
back
}

cfwarp() {
bash <(curl -Ls https://raw.githubusercontent.com/yonggekkk/warp-yg/main/CFwarp.sh)
back
}

pxdrestop(){
echo
readp "1. 停止 pxd \n2. 重启 pxd \n0. 返回主菜单\n请选择：" action
if [[ $action == "1" ]]; then
stop
elif [[ $action == "2" ]]; then
restart
else
show_menu
fi
}

pxdchange(){
echo
readp "1. 更改 pxd 用户名与密码 \n2. 更改 pxd 面板登录端口\n3. 更改 pxd 面板根路径\n4. 重置 pxd 面板设置（面板设置选项中所有设置都恢复出厂设置，登录端口与面板根路径将重新自定义，账号密码不变）\n0. 返回主菜单\n请选择：" action
if [[ $action == "1" ]]; then
userinstall && restart
elif [[ $action == "2" ]]; then
portinstall && restart
elif [[ $action == "3" ]]; then
pathinstall && restart
elif [[ $action == "4" ]]; then
reset_config && restart
else
show_menu
fi
}

check_status() {
if [[ x"${release}" == x"alpine" ]]; then
if [[ ! -f /etc/init.d/pxd ]]; then
return 2
fi
temp=$(rc-service pxd status | awk '{print $3}')
if [[ x"${temp}" == x"started" ]]; then
return 0
else
return 1
fi
else
if [[ ! -f /etc/systemd/system/pxd.service ]]; then
return 2
fi
temp=$(systemctl is-active pxd 2>/dev/null | grep -w active)
if [[ x"${temp}" == x"active" ]]; then
return 0
else
return 1
fi
fi
}

check_enabled() {
if [[ x"${release}" == x"alpine" ]]; then
temp=$(rc-status default | grep pxd | awk '{print $1}')
if [[ x"${temp}" == x"pxd" ]]; then
return 0
else
return 1
fi
else
temp=$(systemctl is-enabled pxd)
if [[ x"${temp}" == x"enabled" ]]; then
return 0
else
return 1
fi
fi
}

check_uninstall() {
check_status
if [[ $? != 2 ]]; then
yellow "pxd已安装，可先选择2卸载，再安装" && sleep 3
if [[ $# == 0 ]]; then
show_menu
fi
return 1
else
return 0
fi
}

check_install() {
check_status
if [[ $? == 2 ]]; then
yellow "未安装pxd，请先安装pxd" && sleep 3
if [[ $# == 0 ]]; then
show_menu
fi
return 1
else
return 0
fi
}

show_status() {
check_status
case $? in
0)
echo -e "pxd状态: $blue已运行$plain"
show_enable_status
;;
1)
echo -e "pxd状态: $yellow未运行$plain"
show_enable_status
;;
2)
echo -e "pxd状态: $red未安装$plain"
esac
show_xray_status
}

show_enable_status() {
check_enabled
if [[ $? == 0 ]]; then
echo -e "pxd自启: $blue是$plain"
else
echo -e "pxd自启: $red否$plain"
fi
}

check_xray_status() {
count=$(pgrep -f xray-linux | wc -l)
if [[ $count -ne 0 ]]; then
return 0
else
return 1
fi
}

show_xray_status() {
check_xray_status
if [[ $? == 0 ]]; then
echo -e "xray状态: $blue已启动$plain"
else
echo -e "xray状态: $red未启动$plain"
fi
}

pxdgo(){
if [[ x"${release}" == x"alpine" ]]; then RS="rc-service pxd restart"; else RS="systemctl restart pxd"; fi
cat>/usr/local/pxd/gopxd.sh<<EOF
#!/bin/sh
[ -z "\$(pidof pxd)" ] && $RS
[ -z "\$(pgrep -f xray-linux)" ] && $RS
for p in \$(ss -tulnp 2>/dev/null | grep -E '"pxd"|xray-linux' | awk '{print \$5}' | sed 's/.*://' | sort -u); do
iptables -C INPUT -p tcp --dport \$p -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p tcp --dport \$p -j ACCEPT >/dev/null 2>&1
iptables -C INPUT -p udp --dport \$p -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p udp --dport \$p -j ACCEPT >/dev/null 2>&1
ip6tables -C INPUT -p tcp --dport \$p -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -p tcp --dport \$p -j ACCEPT >/dev/null 2>&1
ip6tables -C INPUT -p udp --dport \$p -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -p udp --dport \$p -j ACCEPT >/dev/null 2>&1
done
EOF
chmod +x /usr/local/pxd/gopxd.sh
}

cronpxd(){
uncronpxd
crontab -l 2>/dev/null > /tmp/crontab.tmp
echo "* * * * * /usr/local/pxd/gopxd.sh" >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
}

uncronpxd(){
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/gopxd.sh/d' /tmp/crontab.tmp
sed -i '/pxdargoport.log/d' /tmp/crontab.tmp
sed -i '/pxdargopid.log/d' /tmp/crontab.tmp
sed -i '/pxdargoympid/d' /tmp/crontab.tmp
sed -i '/pxdwpphid.log/d' /tmp/crontab.tmp
sed -i '/webpxd/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
}

close(){
fwbak="/root/pxd-firewall-backup-$(date +%Y%m%d%H%M%S)"
mkdir -p "$fwbak"
command -v iptables-save >/dev/null 2>&1 && iptables-save > "$fwbak/iptables.rules" 2>/dev/null
command -v ip6tables-save >/dev/null 2>&1 && ip6tables-save > "$fwbak/ip6tables.rules" 2>/dev/null
command -v ufw >/dev/null 2>&1 && ufw status numbered > "$fwbak/ufw-status.txt" 2>/dev/null
yellow "防火墙规则已备份到 $fwbak，恢复：iptables-restore < $fwbak/iptables.rules"
systemctl stop firewalld.service >/dev/null 2>&1
systemctl disable firewalld.service >/dev/null 2>&1
setenforce 0 >/dev/null 2>&1
ufw disable >/dev/null 2>&1
iptables -P INPUT ACCEPT >/dev/null 2>&1
iptables -P FORWARD ACCEPT >/dev/null 2>&1
iptables -P OUTPUT ACCEPT >/dev/null 2>&1
iptables -t mangle -F >/dev/null 2>&1
iptables -F >/dev/null 2>&1
iptables -X >/dev/null 2>&1
netfilter-persistent save >/dev/null 2>&1
if [[ -n $(apachectl -v 2>/dev/null) ]]; then
systemctl stop httpd.service >/dev/null 2>&1
systemctl disable httpd.service >/dev/null 2>&1
service apache2 stop >/dev/null 2>&1
systemctl disable apache2 >/dev/null 2>&1
fi
sleep 1
green "执行开放端口，关闭防火墙完毕"
}

fwsave(){
netfilter-persistent save >/dev/null 2>&1
if command -v rc-service >/dev/null 2>&1; then rc-update add iptables >/dev/null 2>&1; rc-update add ip6tables >/dev/null 2>&1; rc-service iptables save >/dev/null 2>&1; rc-service ip6tables save >/dev/null 2>&1; fi
}
fwallow(){
for p in "$@"; do
iptables -C INPUT -p tcp --dport $p -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p tcp --dport $p -j ACCEPT >/dev/null 2>&1
iptables -C INPUT -p udp --dport $p -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p udp --dport $p -j ACCEPT >/dev/null 2>&1
ip6tables -C INPUT -p tcp --dport $p -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -p tcp --dport $p -j ACCEPT >/dev/null 2>&1
ip6tables -C INPUT -p udp --dport $p -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -p udp --dport $p -j ACCEPT >/dev/null 2>&1
command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active" && ufw allow $p >/dev/null 2>&1
command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1 && firewall-cmd --permanent --add-port=$p/tcp --add-port=$p/udp >/dev/null 2>&1
done
command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1 && firewall-cmd --reload >/dev/null 2>&1
fwsave
}
openyn(){
if [[ $vi == lxc* || $vi == docker* || $vi == openvz* || $vi == systemd-nspawn* ]]; then
yellow "检测到容器环境（$vi），清空容器内防火墙规则（不影响宿主机，先备份）"
close
return
fi
echo
readp "防火墙处理（不清空现有规则）：\n1、放行面板端口 ${port} 与 80/443，看门狗每分钟自动放行 pxd/xray 监听的随机节点端口（回车默认）\n2、放行全部入站端口（只加 ACCEPT 规则不清空，节点端口直接通，可撤销）\n3、清空全部规则并关闭防火墙（原版行为，先备份到 /root）\n4、跳过，自行处理\n请选择：" action
if [[ -z $action ]] || [[ $action == "1" ]]; then
fwallow ${port} 80 443
green "已放行面板端口 ${port} 与 80/443（tcp+udp，v4+v6）；随机节点端口由看门狗每分钟自动放行"
elif [[ $action == "2" ]]; then
iptables -C INPUT -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -j ACCEPT >/dev/null 2>&1
ip6tables -C INPUT -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -j ACCEPT >/dev/null 2>&1
fwsave
green "已放行全部入站端口（未清空原有规则）；撤销：iptables -D INPUT -j ACCEPT && ip6tables -D INPUT -j ACCEPT"
elif [[ $action == "3" ]]; then
close
elif [[ $action == "4" ]]; then
yellow "已跳过防火墙处理，请自行放行面板与节点端口"
else
red "输入错误,请重新选择" && openyn
fi
}

changeserv(){
echo
readp "1：设置Argo临时、固定隧道\n2：设置vmess与vless节点在订阅链接中的优选IP地址\n3：设置Gitlab订阅分享链接\n4：获取warp-wireguard普通账号配置\n5：设置Hysteria2协议多端口跳跃\n6：设置本地IP订阅分享链接\n0：返回上层\n请选择【0-6】：" menu
if [ "$menu" = "1" ];then
pxdargo
elif [ "$menu" = "2" ];then
pxdcfadd
elif [ "$menu" = "3" ];then
gitlabsub
elif [ "$menu" = "4" ];then
warpwg
elif [ "$menu" = "5" ];then
hyjpport
elif [ "$menu" = "6" ];then
ipsub
else 
show_menu
fi
}

hyjpport(){
readp "指定已设置的Hysteria2协议的主端口：" hyport
readp "设置该主端口转发的跳跃端口【格式：10000-10005,12345】：" hyjpt
while read -r rule; do
iptables -t nat ${rule/-A/-D}
done < <(iptables -t nat -S PREROUTING | grep "DNAT.*to-destination :$hyport$")
while read -r rule; do
ip6tables -t nat ${rule/-A/-D}
done < <(ip6tables -t nat -S PREROUTING | grep "DNAT.*to-destination :$hyport$")
for p in ${hyjpt//,/ }; do
iptables -t nat -C PREROUTING -p udp --dport "${p//-/:}" -j DNAT --to-destination :$hyport 2>/dev/null || iptables -t nat -A PREROUTING -p udp --dport "${p//-/:}" -j DNAT --to-destination :$hyport
ip6tables -t nat -C PREROUTING -p udp --dport "${p//-/:}" -j DNAT --to-destination :$hyport 2>/dev/null || ip6tables -t nat -A PREROUTING -p udp --dport "${p//-/:}" -j DNAT --to-destination :$hyport
done
netfilter-persistent save >/dev/null 2>&1
if command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1; then
rc-update show default 2>/dev/null | grep -q 'iptables' || rc-update add iptables >/dev/null 2>&1
rc-update show default 2>/dev/null | grep -q 'ip6tables' || rc-update add ip6tables >/dev/null 2>&1
rc-service iptables save >/dev/null 2>&1
rc-service ip6tables save >/dev/null 2>&1
fi
sharesub_sbcl >/dev/null 2>&1
green "已设置Hysteria2协议主端口 $hyport 转发的跳跃端口：$hyjpt"
}

ipsub(){
subtokenipsub(){
echo
readp "输入订阅链接路径密码（回车表示pxd面版登录根路径）：" menu
if [ -z "$menu" ]; then
subtoken="$(/usr/local/pxd/pxd setting -show 2>/dev/null | awk -F': ' 'NR==4{print $2}' | tr -d '/')"
else
subtoken="$menu"
fi
rm -rf /root/webpxd/"$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"
echo $subtoken > /usr/local/pxd/subtoken.log
green "订阅链接路径密码：$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"
}
subportipsub(){
echo
readp "输入未被占用且可用的订阅链接端口（回车表示随机端口）：" menu
if [ -z "$menu" ]; then
subport=$(shuf -i 10000-65535 -n 1)
else
subport="$menu"
fi
echo $subport > /usr/local/pxd/subport.log
green "订阅链接端口：$(cat /usr/local/pxd/subport.log 2>/dev/null)"
}
echo
green "注意：目前订阅仅支持生成HY2、vmess的argo固定临时、vmess/vless/trojan+ws/tcp+(tls)、SS、vless-tcp-reality的配置"
yellow "其他传输协议及ECN等加密目前不支持"
echo
yellow "1：重置安装本地IP订阅链接"
yellow "2：更换订阅链接路径密码"
yellow "3：更换订阅链接端口"
yellow "4：卸载本地IP订阅链接"
yellow "0：返回上层"
readp "请选择【0-4】：" menu
if [ "$menu" = "1" ]; then
subtokenipsub && subportipsub
elif [ "$menu" = "2" ];then
subtokenipsub
elif [ "$menu" = "3" ];then
subportipsub
elif [ "$menu" = "4" ];then
kill -15 $(pgrep -f 'webpxd' 2>/dev/null) >/dev/null 2>&1
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/webpxd/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
rm -rf /root/webpxd
rm -rf /etc/local.d/alpinesub.start
green "本地IP订阅链接已卸载完成" && exit
else
changeserv
fi
echo
green "请稍后…………"
kill -15 $(pgrep -f 'webpxd' 2>/dev/null) >/dev/null 2>&1
mkdir -p /root/webpxd/"$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"
ln -sf /usr/local/pxd/bin/clmi.yaml /root/webpxd/"$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"/clmi.yaml
ln -sf /usr/local/pxd/bin/sbox.json /root/webpxd/"$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"/sbox.json
ln -sf /usr/local/pxd/bin/jhsub.txt /root/webpxd/"$(cat /usr/local/pxd/subtoken.log 2>/dev/null)"/jhsub.txt
if command -v apk >/dev/null 2>&1; then
busybox-extras httpd -f -p "$(cat /usr/local/pxd/subport.log 2>/dev/null)" -h /root/webpxd > /dev/null 2>&1 &
else
busybox httpd -f -p "$(cat /usr/local/pxd/subport.log 2>/dev/null)" -h /root/webpxd > /dev/null 2>&1 &
fi
sleep 5
if command -v apk >/dev/null 2>&1; then
cat > /etc/local.d/alpinesub.start <<'EOF'
#!/bin/bash
sleep 10
busybox-extras httpd -f -p $(cat /usr/local/pxd/subport.log 2>/dev/null) -h /root/webpxd > /dev/null 2>&1 &
EOF
chmod +x /etc/local.d/alpinesub.start
rc-update add local default >/dev/null 2>&1
else
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/webpxd/d' /tmp/crontab.tmp
echo '@reboot sleep 10 && /bin/bash -c "busybox httpd -f -p $(cat /usr/local/pxd/subport.log 2>/dev/null) -h /root/webpxd > /dev/null 2>&1 &"' >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
fi
sharesub_sbcl >/dev/null 2>&1 && green "本地IP订阅链接已更新完成" && sleep 2 && pxd
}

warpwg(){
warpcode(){
reg(){
keypair=$(openssl genpkey -algorithm X25519|openssl pkey -text -noout)
private_key=$(echo "$keypair" | awk '/priv:/{flag=1; next} /pub:/{flag=0} flag' | tr -d '[:space:]' | xxd -r -p | base64)
public_key=$(echo "$keypair" | awk '/pub:/{flag=1} flag' | tr -d '[:space:]' | xxd -r -p | base64)
curl -X POST 'https://api.cloudflareclient.com/v0a2158/reg' -sL --tlsv1.3 \
-H 'CF-Client-Version: a-7.21-0721' -H 'Content-Type: application/json' \
-d \
'{
"key":"'${public_key}'",
"tos":"'$(date +"%Y-%m-%dT%H:%M:%S.000Z")'"
}' \
| python3 -m json.tool | sed "/\"account_type\"/i\         \"private_key\": \"$private_key\","
}
reserved(){
reserved_str=$(echo "$warp_info" | grep 'client_id' | cut -d\" -f4)
reserved_hex=$(echo "$reserved_str" | base64 -d | xxd -p)
reserved_dec=$(echo "$reserved_hex" | fold -w2 | while read HEX; do printf '%d ' "0x${HEX}"; done | awk '{print "["$1", "$2", "$3"]"}')
echo -e "{\n    \"reserved_dec\": $reserved_dec,"
echo -e "    \"reserved_hex\": \"0x$reserved_hex\","
echo -e "    \"reserved_str\": \"$reserved_str\"\n}"
}
result() {
echo "$warp_reserved" | grep -P "reserved" | sed "s/ //g" | sed 's/:"/: "/g' | sed 's/:\[/: \[/g' | sed 's/\([0-9]\+\),\([0-9]\+\),\([0-9]\+\)/\1, \2, \3/' | sed 's/^"/    "/g' | sed 's/"$/",/g'
echo "$warp_info" | grep -P "(private_key|public_key|\"v4\": \"172.16.0.2\"|\"v6\": \"2)" | sed "s/ //g" | sed 's/:"/: "/g' | sed 's/^"/    "/g'
echo "}"
}
warp_info=$(reg) 
warp_reserved=$(reserved) 
result
}
output=$(warpcode)
if ! echo "$output" 2>/dev/null | grep -w "private_key" > /dev/null; then
v6=2606:4700:110:8f20:f22e:2c8d:d8ee:fe7
pvk=SGU6hx3CJAWGMr6XYoChvnrKV61hxAw2S4VlgBAxzFs=
res=[15,242,244]
else
pvk=$(echo "$output" | sed -n 4p | awk '{print $2}' | tr -d ' "' | sed 's/.$//')
v6=$(echo "$output" | sed -n 7p | awk '{print $2}' | tr -d ' "')
res=$(echo "$output" | sed -n 1p | awk -F":" '{print $NF}' | tr -d ' ' | sed 's/.$//')
fi
green "成功生成warp-wireguard普通账号配置，进入pxd面板-面板设置-Xray配置出站设置，进行三要素替换"
blue "Private_key私钥：$pvk"
blue "IPV6地址：$v6"
blue "reserved值：$res"
}

cloudflaredargo(){
if [ ! -e /usr/local/pxd/cloudflared ]; then
case $(uname -m) in
aarch64) cpu=arm64;;
x86_64) cpu=amd64;;
#aarch64) cpu=car;;
#x86_64) cpu=cam;;
esac
curl -L -o /usr/local/pxd/cloudflared -# --retry 2 https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$cpu
chmod +x /usr/local/pxd/cloudflared
fi
green "Argo版本：V$(/usr/local/pxd/cloudflared version 2>/dev/null | awk '{print $3}')"
}

pxdargo(){
echo
yellow "开启Argo隧道节点的三个前提要求："
green "一、节点的传输协议是WS"
green "二、节点的TLS必须关闭"
green "三、节点的请求头留空不设"
green "节点类别可选：vmess-ws、vless-ws、trojan-ws、shadowsocks-ws。推荐vmess-ws"
echo
yellow "1：设置Argo临时隧道"
yellow "2：设置Argo固定隧道"
yellow "0：返回上层"
readp "请选择【0-2】：" menu
if [ "$menu" = "1" ]; then
cfargo
elif [ "$menu" = "2" ]; then
cfargoym
else
changeserv
fi
}

cfargo(){
echo
yellow "1：重置Argo临时隧道域名"
yellow "2：停止Argo临时隧道"
yellow "0：返回上层"
readp "请选择【0-2】：" menu
if [ "$menu" = "1" ]; then
readp "请输入Argo监听的WS节点端口：" port
echo "$port" > /usr/local/pxd/pxdargoport.log
cloudflaredargo
i=0
while [ $i -le 4 ]; do let i++
yellow "第$i次刷新验证Cloudflared Argo隧道域名有效性，请稍等……"
if [[ -n $(ps -e | grep cloudflared) ]]; then
kill -15 $(cat /usr/local/pxd/pxdargopid.log 2>/dev/null) >/dev/null 2>&1
fi
/usr/local/pxd/cloudflared tunnel --url http://localhost:$port --edge-ip-version auto --no-autoupdate --protocol http2 > /usr/local/pxd/argo.log 2>&1 &
echo "$!" > /usr/local/pxd/pxdargopid.log
sleep 20
if [[ -n $(curl -sL https://$(cat /usr/local/pxd/argo.log 2>/dev/null | grep -a trycloudflare.com | awk 'NR==2{print}' | awk -F// '{print $2}' | awk '{print $1}')/ -I | awk 'NR==1 && /404|400|503/') ]]; then
argo=$(cat /usr/local/pxd/argo.log 2>/dev/null | grep -a trycloudflare.com | awk 'NR==2{print}' | awk -F// '{print $2}' | awk '{print $1}')
blue "Argo隧道申请成功，域名验证有效：$argo"
break
fi
if [ $i -eq 5 ]; then
red "请注意"
yellow "1：请确保你输入的端口是pxd已创建WS协议端口"
yellow "2：Argo域名验证暂不可用，稍后可能会自动恢复，或者再次重置" && sleep 2
fi
done
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdargoport.log/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
crontab -l 2>/dev/null > /tmp/crontab.tmp
echo '@reboot sleep 10 && /bin/bash -c "/usr/local/pxd/cloudflared tunnel --url http://localhost:$(cat /usr/local/pxd/pxdargoport.log) --edge-ip-version auto --no-autoupdate --protocol http2 > /usr/local/pxd/argo.log 2>&1 & pid=\$! && echo \$pid > /usr/local/pxd/pxdargopid.log"' >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
sharesub_sbcl >/dev/null 2>&1
elif [ "$menu" = "2" ]; then
kill -15 $(cat /usr/local/pxd/pxdargopid.log 2>/dev/null) >/dev/null 2>&1
rm -rf /usr/local/pxd/argo.log /usr/local/pxd/pxdargopid.log /usr/local/pxd/pxdargoport.log /usr/local/pxd/cloudflared
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdargopid.log/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "已卸载Argo临时隧道"
sharesub_sbcl >/dev/null 2>&1
else
pxdargo
fi
}

cfargoym(){
echo
if [[ -f /usr/local/pxd/pxdargotoken.log && -f /usr/local/pxd/pxdargoym.log ]]; then
green "当前Argo固定隧道域名：$(cat /usr/local/pxd/pxdargoym.log 2>/dev/null)"
green "当前Argo固定隧道Token：$(cat /usr/local/pxd/pxdargotoken.log 2>/dev/null)"
fi
echo
green "请确保Cloudflare官网 --- Zero Trust --- Networks --- Tunnels已设置完成"
yellow "1：重置/设置Argo固定隧道域名"
yellow "2：停止Argo固定隧道"
yellow "0：返回上层"
readp "请选择【0-2】：" menu
if [ "$menu" = "1" ]; then
readp "请输入Argo监听的WS节点端口：" port
echo "$port" > /usr/local/pxd/pxdargoymport.log
cloudflaredargo
readp "输入Argo固定隧道Token: " argotoken
readp "输入Argo固定隧道域名: " argoym
if [[ -n $(ps -e | grep cloudflared) ]]; then
kill -15 $(cat /usr/local/pxd/pxdargoympid.log 2>/dev/null) >/dev/null 2>&1
fi
echo
if [[ -n "${argotoken}" && -n "${argoym}" ]]; then
nohup setsid /usr/local/pxd/cloudflared tunnel --no-autoupdate --edge-ip-version auto --protocol http2 run --token ${argotoken} >/dev/null 2>&1 & echo "$!" > /usr/local/pxd/pxdargoympid.log
sleep 20
fi
echo ${argoym} > /usr/local/pxd/pxdargoym.log
echo ${argotoken} > /usr/local/pxd/pxdargotoken.log
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdargoympid/d' /tmp/crontab.tmp
echo '@reboot sleep 10 && /bin/bash -c "nohup setsid /usr/local/pxd/cloudflared tunnel --no-autoupdate --edge-ip-version auto --protocol http2 run --token $(cat /usr/local/pxd/pxdargotoken.log 2>/dev/null) >/dev/null 2>&1 & pid=\$! && echo \$pid > /usr/local/pxd/pxdargoympid.log"' >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
argo=$(cat /usr/local/pxd/pxdargoym.log 2>/dev/null)
blue "Argo固定隧道设置完成，固定域名：$argo"
sharesub_sbcl >/dev/null 2>&1
elif [ "$menu" = "2" ]; then
kill -15 $(cat /usr/local/pxd/pxdargoympid.log 2>/dev/null) >/dev/null 2>&1
rm -rf /usr/local/pxd/pxdargoym.log /usr/local/pxd/pxdargoymport.log /usr/local/pxd/pxdargoympid.log /usr/local/pxd/pxdargotoken.log /usr/local/pxd/cloudflared
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdargoympid/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "已卸载Argo固定隧道"
sharesub_sbcl >/dev/null 2>&1
else
pxdargo
fi
}

pxdcfadd(){
[[ -s /usr/local/pxd/bin/pxdcdnip_ws.txt ]] && cdnwsname=$(cat /usr/local/pxd/bin/pxdcdnip_ws.txt 2>/dev/null)  || cdnwsname='域名或IP直连'
[[ -s /usr/local/pxd/bin/pxdcdnip_argo.txt ]] && cdnargoname=$(cat /usr/local/pxd/bin/pxdcdnip_argo.txt 2>/dev/null)  || cdnargoname=www.visa.com.sg
echo
green "推荐使用稳定的世界大厂或组织的CDN网站作为客户端优选IP地址："
blue "www.visa.com.sg"
blue "www.wto.org"
blue "www.web.com"
echo
yellow "1：设置所有主节点vmess/vless订阅节点客户端优选IP地址 【当前正使用：$cdnwsname】"
yellow "2：设置Argo节点vmess/vless订阅节点客户端优选IP地址 【当前正使用：$cdnargoname】"
yellow "0：返回上层"
readp "请选择【0-2】：" menu
if [ "$menu" = "1" ]; then
red "请确保本地IP已解析到CF托管的域名上，节点端口已设置为13个CF标准端口："
red "关tls端口：2052、2082、2086、2095、80、8880、8080"
red "开tls端口：2053、2083、2087、2096、8443、443"
red "如果VPS不支持以上13个CF标准端口（NAT类VPS），请在CF规则页面---Origin Rules页面下设置好回源规则" && sleep 2
echo
readp "输入自定义的优选IP/域名 (回车跳过表示恢复本地IP直连)：" menu
[[ -z "$menu" ]] && > /usr/local/pxd/bin/pxdcdnip_ws.txt || echo "$menu" > /usr/local/pxd/bin/pxdcdnip_ws.txt
green "设置成功，可选择7刷新" && sharesub_sbcl >/dev/null 2>&1 && show_menu
elif [ "$menu" = "2" ]; then
red "请确保Argo临时隧道或者固定隧道的节点功能已启用" && sleep 2
readp "输入自定义的优选IP/域名 (回车跳过表示用默认优选域名：www.visa.com.sg)：" menu
[[ -z "$menu" ]] && > /usr/local/pxd/bin/pxdcdnip_argo.txt || echo "$menu" > /usr/local/pxd/bin/pxdcdnip_argo.txt
green "设置成功，可选择7刷新" && sharesub_sbcl >/dev/null 2>&1 && show_menu
else
changeserv
fi
}

gitlabsub(){
echo
green "请确保Gitlab官网上已建立项目，已开启推送功能，已获取访问令牌"
yellow "1：重置/设置Gitlab订阅链接"
yellow "0：返回上层"
readp "请选择【0-1】：" menu
if [ "$menu" = "1" ]; then
chown -R root:root /usr/local/pxd/bin /usr/local/pxd
cd /usr/local/pxd/bin
readp "输入登录邮箱: " email
readp "输入访问令牌: " token
readp "输入用户名: " userid
readp "输入项目名: " project
echo
green "多台VPS可共用一个令牌及项目名，可创建多个分支订阅链接"
green "回车跳过表示不新建，仅使用主分支main订阅链接(首台VPS建议回车跳过)"
readp "新建分支名称(可随意填写): " gitlabml
echo
sharesub_sbcl >/dev/null 2>&1
if [[ -z "$gitlabml" ]]; then
gitlab_ml=''
git_sk=main
rm -rf /usr/local/pxd/bin/gitlab_ml_ml
else
gitlab_ml=":${gitlabml}"
git_sk="${gitlabml}"
echo "${gitlab_ml}" > /usr/local/pxd/bin/gitlab_ml_ml
fi
echo "$token" > /usr/local/pxd/bin/gitlabtoken.txt
rm -rf /usr/local/pxd/bin/.git
git init >/dev/null 2>&1
git add sbox.json clmi.yaml jhsub.txt>/dev/null 2>&1
git config --global user.email "${email}" >/dev/null 2>&1
git config --global user.name "${userid}" >/dev/null 2>&1
git commit -m "commit_add_$(date +"%F %T")" >/dev/null 2>&1
branches=$(git branch)
if [[ $branches == *master* ]]; then
git branch -m master main >/dev/null 2>&1
fi
git remote add origin https://${token}@gitlab.com/${userid}/${project}.git >/dev/null 2>&1
if [[ $(ls -a | grep '^\.git$') ]]; then
cat > /usr/local/pxd/bin/gitpush.sh <<EOF
#!/usr/bin/expect
spawn bash -c "git push -f origin main${gitlab_ml}"
expect "Password for 'https://$(cat /usr/local/pxd/bin/gitlabtoken.txt 2>/dev/null)@gitlab.com':"
send "$(cat /usr/local/pxd/bin/gitlabtoken.txt 2>/dev/null)\r"
interact
EOF
chmod +x gitpush.sh
./gitpush.sh "git push -f origin main${gitlab_ml}" cat /usr/local/pxd/bin/gitlabtoken.txt >/dev/null 2>&1
echo "https://gitlab.com/api/v4/projects/${userid}%2F${project}/repository/files/sbox.json/raw?ref=${git_sk}&private_token=${token}" > /usr/local/pxd/bin/sing_box_gitlab.txt
echo "https://gitlab.com/api/v4/projects/${userid}%2F${project}/repository/files/clmi.yaml/raw?ref=${git_sk}&private_token=${token}" > /usr/local/pxd/bin/clash_meta_gitlab.txt
echo "https://gitlab.com/api/v4/projects/${userid}%2F${project}/repository/files/jhsub.txt/raw?ref=${git_sk}&private_token=${token}" > /usr/local/pxd/bin/pxd_ty_gitlab.txt
sharesubshow
else
yellow "设置Gitlab订阅链接失败，请反馈"
fi
cd
else
changeserv
fi
}

sharesubshow(){
green "当前X-ui-Sing-box节点已更新并推送"
green "Sing-box订阅链接如下："
blue "$(cat /usr/local/pxd/bin/sing_box_gitlab.txt 2>/dev/null)"
echo
green "Sing-box订阅链接二维码如下："
qrencode -o - -t ANSIUTF8 "$(cat /usr/local/pxd/bin/sing_box_gitlab.txt 2>/dev/null)"
sleep 3
echo
echo "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo
green "当前X-ui-Clash-meta节点配置已更新并推送"
green "Clash-meta订阅链接如下："
blue "$(cat /usr/local/pxd/bin/clash_meta_gitlab.txt 2>/dev/null)"
echo
green "Clash-meta订阅链接二维码如下："
qrencode -o - -t ANSIUTF8 "$(cat /usr/local/pxd/bin/clash_meta_gitlab.txt 2>/dev/null)"
sleep 3
echo
echo "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo
green "当前X-ui聚合通用节点配置已更新并推送"
green "聚合通用节点订阅链接如下："
blue "$(cat /usr/local/pxd/bin/pxd_ty_gitlab.txt 2>/dev/null)"
sleep 3
echo
yellow "可以在网页上输入以上三个订阅链接查看配置内容，如果无配置内容，请自检Gitlab相关设置并重置"
echo
}

sharesub(){
sharesub_sbcl
echo
red "Gitlab订阅链接如下："
echo
cd /usr/local/pxd/bin
if [[ $(ls -a | grep '^\.git$') ]]; then
if [ -f /usr/local/pxd/bin/gitlab_ml_ml ]; then
gitlab_ml=$(cat /usr/local/pxd/bin/gitlab_ml_ml)
fi
git rm --cached sbox.json clmi.yaml jhsub.txt >/dev/null 2>&1
git commit -m "commit_rm_$(date +"%F %T")" >/dev/null 2>&1
git add sbox.json clmi.yaml jhsub.txt >/dev/null 2>&1
git commit -m "commit_add_$(date +"%F %T")" >/dev/null 2>&1
chmod +x gitpush.sh
./gitpush.sh "git push -f origin main${gitlab_ml}" cat /usr/local/pxd/bin/gitlabtoken.txt >/dev/null 2>&1
sharesubshow
else
yellow "未设置Gitlab订阅链接"
fi
cd
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
red "🚀pxd聚合通用节点分享链接显示如下："
red "文件目录 /usr/local/pxd/bin/jhsub.txt ，可直接在客户端剪切板导入添加" && sleep 2
echo
cat /usr/local/pxd/bin/jhsub.txt
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
red "🚀pxd-Clash-Meta配置文件操作如下："
red "文件目录 /usr/local/pxd/bin/clmi.yaml ，复制自建以yaml文件格式为准" 
echo
red "输入：cat /usr/local/pxd/bin/clmi.yaml 即可显示配置内容" && sleep 2
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
red "🚀PXD-Sing-box-SFA/SFI/SFW配置文件操作如下："
red "文件目录 /usr/local/pxd/bin/sbox.json ，复制自建以json文件格式为准"
echo
red "输入：cat /usr/local/pxd/bin/sbox.json 即可显示配置内容" && sleep 2
echo
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo
}

sharesub_sbcl(){
if [[ -s /usr/local/pxd/bin/pxdcdnip_argo.txt ]]; then
cdnargo=$(cat /usr/local/pxd/bin/pxdcdnip_argo.txt 2>/dev/null)
else
cdnargo=www.visa.com.sg
fi
green "请稍等……"
cat > /usr/local/pxd/bin/sbox.json <<EOF
{
  "log": {
    "level": "info",
    "timestamp": true
  },
  "http_clients": [
    {
      "tag": "rule-set-direct"
    }
  ],
  "dns": {
    "servers": [
      {
        "type": "fakeip",
        "tag": "fakeip",
        "inet4_range": "198.18.0.0/15",
        "inet6_range": "fc00::/18"
      },
      {
        "type": "udp",
        "tag": "dns-cn",
        "server": "223.5.5.5",
        "server_port": 53
      },
      {
        "type": "https",
        "tag": "dns-proxy",
        "server": "dns.google",
        "domain_resolver": "dns-cn",
        "detour": "proxy"
      }
    ],
    "rules": [
      {
        "rule_set": [
          "geosite-cn"
        ],
        "action": "route",
        "server": "dns-cn"
      },
      {
        "query_type": [
          "A",
          "AAAA"
        ],
        "action": "route",
        "server": "fakeip"
      }
    ],
    "final": "dns-proxy",
    "strategy": "prefer_ipv4",
    "cache_capacity": 8192,
    "optimistic": {
      "enabled": true,
      "timeout": "1h"
    },
    "timeout": "10s",
    "reverse_mapping": true
  },
  "inbounds": [
    {
      "type": "tun",
      "tag": "tun-in",
      "address": [
        "172.19.0.1/30",
        "fdfe:dcba:9876::1/126"
      ],
      "auto_route": true,
      "strict_route": true,
      "mtu": 1420
    }
  ],
  "route": {
    "default_http_client": "rule-set-direct",
    "default_domain_resolver": "dns-cn",
    "auto_detect_interface": true,
    "rule_set": [
      {
        "tag": "geosite-cn",
        "type": "remote",
        "format": "binary",
        "url": "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@sing/geo/geosite/cn.srs"
      },
      {
        "tag": "geoip-cn",
        "type": "remote",
        "format": "binary",
        "url": "https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@sing/geo/geoip/cn.srs"
      }
    ],
    "rules": [
      {
        "inbound": [
          "tun-in"
        ],
        "protocol": [
          "dns"
        ],
        "action": "hijack-dns"
      },
      {
        "clash_mode": "Global",
        "action": "route",
        "outbound": "proxy"
      },
      {
        "ip_is_private": true,
        "action": "route",
        "outbound": "direct"
      },
      {
        "rule_set": [
          "geosite-cn"
        ],
        "action": "route",
        "outbound": "direct"
      },
      {
        "rule_set": [
          "geoip-cn"
        ],
        "action": "route",
        "outbound": "direct"
      },
      {
        "clash_mode": "Direct",
        "action": "route",
        "outbound": "direct"
      },
      {
        "network": [
          "tcp",
          "udp"
        ],
        "port": 853,
        "action": "reject"
      }
    ],
    "final": "proxy"
  },
  "experimental": {
    "cache_file": {
      "enabled": true,
      "store_dns": true
    },
    "clash_api": {
      "external_controller": "127.0.0.1:9090",
      "external_ui": "ui",
      "default_mode": "Rule"
    }
  },
  "outbounds": [

//_0

    {
      "tag": "proxy",
      "type": "selector",
      "default": "auto",
      "outbounds": [
        "auto",

//_1

      ]
    },
    {
      "tag": "auto",
      "type": "urltest",
      "outbounds": [

//_2

       ],
       "url": "http://www.gstatic.com/generate_204",
       "interval": "10m",
       "tolerance": 30,
       "idle_timeout": "30m"
        },
    {
      "tag": "direct",
      "type": "direct"
    }
    ]
}
EOF

cat > /usr/local/pxd/bin/clmi.yaml <<EOF
port: 7890
allow-lan: true
mode: rule
log-level: info
unified-delay: true
dns:
  enable: true 
  listen: "0.0.0.0:1053"
  ipv6: true
  prefer-h3: false
  respect-rules: true
  use-system-hosts: false
  cache-algorithm: "arc"
  enhanced-mode: "fake-ip"
  fake-ip-range: "198.18.0.1/16"
  fake-ip-filter:
    - "+.lan"
    - "+.local"
    - "+.msftconnecttest.com"
    - "+.msftncsi.com"
    - "localhost.ptlogin2.qq.com"
    - "localhost.sec.qq.com"
    - "+.in-addr.arpa"
    - "+.ip6.arpa"
    - "time.*.com"
    - "time.*.gov"
    - "pool.ntp.org"
    - "localhost.work.weixin.qq.com"
  direct-nameserver:
    - "https://223.5.5.5/dns-query"
    - "https://doh.pub/dns-query"
  nameserver-policy:
    "geosite:cn,private":
      - "https://223.5.5.5/dns-query"
      - "https://doh.pub/dns-query"
  nameserver:
    - "https://1.1.1.1/dns-query"
    - "https://8.8.8.8/dns-query"
  proxy-server-nameserver:
    - "https://223.5.5.5/dns-query"
    - "https://doh.pub/dns-query"

proxies:

#_0

proxy-groups:
- name: 负载均衡
  type: load-balance
  url: https://www.gstatic.com/generate_204
  interval: 300
  strategy: round-robin
  proxies: 

#_1


- name: 自动选择
  type: url-test
  url: https://www.gstatic.com/generate_204
  interval: 300
  tolerance: 50
  proxies:  

#_2                         
    
- name: 🌍选择代理节点
  type: select
  proxies:
    - 负载均衡                                         
    - 自动选择
    - DIRECT

#_3

rules:
  - GEOSITE,private,DIRECT
  - GEOSITE,CN,DIRECT
  - GEOIP,LAN,DIRECT,no-resolve
  - GEOIP,CN,DIRECT
  - MATCH,🌍选择代理节点
EOF

pxd_sb_cl(){
sed -i "/#_0/r /usr/local/pxd/bin/cl${i}.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - $tag" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - $tag" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - $tag" /usr/local/pxd/bin/clmi.yaml
sed -i "/\/\/_0/r /usr/local/pxd/bin/sb${i}.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"$tag\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"$tag\"," /usr/local/pxd/bin/sbox.json
}

inbounds=$(jq '.inbounds | map(select(.protocol == "hysteria" or .protocol == "vless" or .protocol == "vmess" or .protocol == "trojan" or .protocol == "shadowsocks"))' /usr/local/pxd/bin/config.json)
tag_count=$(echo "$inbounds" | jq 'length')
for ((i=0; i<tag_count; i++)); do
echo "$inbounds" | jq -c ".[$i]" > "/usr/local/pxd/bin/$((i+1)).log"
done

rm -rf /usr/local/pxd/bin/jhsub.txt
xip1=$(cat /usr/local/pxd/xip 2>/dev/null | sed -n 1p)
ymip=$(cat /root/ygkkkca/ca.log 2>/dev/null)
directory="/usr/local/pxd/bin/"
for i in $(seq 1 $tag_count); do
file="${directory}${i}.log"
if [ -f "$file" ]; then
#hysteria
if grep -q "hysteria" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
tls=$(jq -r '.streamSettings.tlsSettings.serverName' /usr/local/pxd/bin/${i}.log)
if [[ -n $tls ]]; then
hy2_ins=false 
hy2_name=$tls
else
SHA256=$(openssl x509 -in /root/ygkkkcaz/cert.crt -outform DER | sha256sum | awk '{print $1}')
hy2_ins=true 
hy2_name=www.bing.com
fi
uuid=$(jq -r '.settings.clients[0].auth' /usr/local/pxd/bin/${i}.log)
hy2_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$hy2_port-hy2
hy2_ports=$(iptables -t nat -nL --line 2>/dev/null | grep -w "$hy2_port" | awk '{print $8}' | sed 's/dpts://; s/dpt://' | tr '\n' ',' | sed 's/,$//')
if [[ -n $hy2_ports ]]; then
cmhy2pt=$(echo $hy2_ports | tr ':' '-')
hyps="&mport=$cmhy2pt"
sbhy2pt=$(echo "$hy2_ports" | grep -o '[0-9]\+:[0-9]\+' | sed 's/.*/"&"/' | paste -sd,)
else
hyps=
fi
sbhy2ports(){
if [[ -n $hy2_ports ]]; then
    cat <<EOF
  "server_ports": [ $sbhy2pt ],
EOF
fi
}

cat > /usr/local/pxd/bin/sb${i}.log <<EOF

    {
        "type": "hysteria2",
        "tag": "$tag",
        "server": "$servip",
        "server_port": $hy2_port,
$(sbhy2ports)
        "password": "$uuid",
        "tls": {
            "enabled": true,
            "server_name": "$hy2_name",
            "insecure": $hy2_ins,
            "alpn": [
                "h3"
            ]
        }
    },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                            
  type: hysteria2                                      
  server: $servip                               
  port: $hy2_port
  ports: $cmhy2pt
  password: $uuid                          
  alpn:
    - h3
  sni: $hy2_name                               
  skip-cert-verify: $hy2_ins
  fast-open: true

EOF
echo "hysteria2://$uuid@$servip:$hy2_port?security=tls&alpn=h3&insecure=0&allowInsecure=0$hyps&sni=$hy2_name&pinSHA256=$SHA256#$tag" >>/usr/local/pxd/bin/jhsub.txt
unset SHA256
pxd_sb_cl

#vless-reality-vision
elif ! grep -q "xhttp" "$file" && grep -q "vless" "$file" && grep -q "reality" "$file" && grep -q "vision" "$file"; then
finger=$(jq -r '.streamSettings.realitySettings.fingerprint' /usr/local/pxd/bin/${i}.log)
vl_name=$(jq -r '.streamSettings.realitySettings.serverNames[0]' /usr/local/pxd/bin/${i}.log)
public_key=$(jq -r '.streamSettings.realitySettings.publicKey' /usr/local/pxd/bin/${i}.log)
short_id=$(jq -r '.streamSettings.realitySettings.shortIds[0]' /usr/local/pxd/bin/${i}.log)
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vl_port-vless-reality-vision
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

 {
      "type": "vless",
      "tag": "$tag",
      "server": "$xip1",
      "server_port": $vl_port,
      "uuid": "$uuid",
      "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true,
        "server_name": "$vl_name",
        "utls": {
          "enabled": true,
          "fingerprint": "$finger"
        },
      "reality": {
          "enabled": true,
          "public_key": "$public_key",
          "short_id": "$short_id"
        }
      }
    },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag               
  type: vless
  server: $xip1                         
  port: $vl_port                                
  uuid: $uuid   
  network: tcp
  udp: true
  tls: true
  flow: xtls-rprx-vision
  servername: $vl_name                 
  reality-opts: 
    public-key: $public_key    
    short-id: $short_id
    support-x25519mlkem768: true
  client-fingerprint: $finger   

EOF
echo "vless://$uuid@$xip1:$vl_port?type=tcp&security=reality&sni=$vl_name&pbk=$public_key&flow=xtls-rprx-vision&sid=$short_id&fp=$finger#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#vless-tcp-vision
elif ! grep -q "xhttp" "$file" && grep -q "vless" "$file" && grep -q "vision" "$file" && grep -q "keyFile" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vl_port-vless-tcp-vision
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vl_port,
            "tag": "$tag",
            "tls": {
                "enabled": true,
                "insecure": false
            },
            "type": "vless",
            "flow": "xtls-rprx-vision",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag           
  type: vless
  server: $servip                     
  port: $vl_port                                  
  uuid: $uuid  
  network: tcp
  tls: true
  udp: true
  flow: xtls-rprx-vision


EOF
echo "vless://$uuid@$servip:$vl_port?type=tcp&security=tls&flow=xtls-rprx-vision#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#vless-ws
elif ! grep -q "xhttp" "$file" && grep -q "vless" "$file" && grep -q "ws" "$file" && ! grep -qw "{}}}" "$file"; then
ws_path=$(jq -r '.streamSettings.wsSettings.path' /usr/local/pxd/bin/${i}.log)
tls=$(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
if [[ $tls == 'tls' ]]; then
tls=true 
tlsw=tls
else
tls=false 
tlsw=''
fi
if ! [[ "$vl_port" =~ ^(2052|2082|2086|2095|80|8880|8080|2053|2083|2087|2096|8443|443)$ ]] && [[ -s /usr/local/pxd/bin/pxdcdnip_ws.txt ]]; then
servip=$(cat /usr/local/pxd/bin/pxdcdnip_ws.txt 2>/dev/null)
if [[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]]; then
vl_port=8443
tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-回源-vless-ws-tls
else
vl_port=8880
tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-回源-vless-ws
fi
elif [[ "$vl_port" =~ ^(2052|2082|2086|2095|80|8880|8080|2053|2083|2087|2096|8443|443)$ ]] && [[ -s /usr/local/pxd/bin/pxdcdnip_ws.txt ]]; then
servip=$(cat /usr/local/pxd/bin/pxdcdnip_ws.txt 2>/dev/null)
[[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]] && tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vless-ws-tls || tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vless-ws
else
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
[[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]] && tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vless-ws-tls || tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vless-ws
fi
vl_name=$(jq -r '.streamSettings.wsSettings.headers.Host' /usr/local/pxd/bin/${i}.log)
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)

cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vl_port,
            "tag": "$tag",
            "tls": {
                "enabled": $tls,
                "server_name": "$vl_name",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$vl_name"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: vless
  server: $servip                       
  port: $vl_port                                     
  uuid: $uuid     
  udp: true
  tls: $tls
  network: ws
  servername: $vl_name                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $vl_name 

EOF
echo "vless://$uuid@$servip:$vl_port?type=ws&security=$tlsw&sni=$vl_name&path=$ws_path&host=$vl_name#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#vmess-ws
elif grep -q "vmess" "$file" && grep -q "ws" "$file" && ! grep -qw "{}}}" "$file"; then
ws_path=$(jq -r '.streamSettings.wsSettings.path' /usr/local/pxd/bin/${i}.log)
vm_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tls=$(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log)
if [[ $tls == 'tls' ]]; then
tls=true 
tlsw=tls
else
tls=false 
tlsw=''
fi
if ! [[ "$vm_port" =~ ^(2052|2082|2086|2095|80|8880|8080|2053|2083|2087|2096|8443|443)$ ]] && [[ -s /usr/local/pxd/bin/pxdcdnip_ws.txt ]]; then
servip=$(cat /usr/local/pxd/bin/pxdcdnip_ws.txt 2>/dev/null)
if [[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]]; then
vm_port=8443
tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-回源-vmess-ws-tls
else
vm_port=8880
tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-回源-vmess-ws
fi
elif [[ "$vm_port" =~ ^(2052|2082|2086|2095|80|8880|8080|2053|2083|2087|2096|8443|443)$ ]] && [[ -s /usr/local/pxd/bin/pxdcdnip_ws.txt ]]; then
servip=$(cat /usr/local/pxd/bin/pxdcdnip_ws.txt 2>/dev/null)
[[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]] && tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vmess-ws-tls || tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vmess-ws
else
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
[[ $(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log) == 'tls' ]] && tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vmess-ws-tls || tag=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)-vmess-ws
fi
vm_name=$(jq -r '.streamSettings.wsSettings.headers.Host' /usr/local/pxd/bin/${i}.log)
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vm_port,
            "tag": "$tag",
            "tls": {
                "enabled": $tls,
                "server_name": "$vm_name",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$vm_name"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: vmess
  server: $servip                        
  port: $vm_port                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: $tls
  network: ws
  servername: $vm_name                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $vm_name

EOF
echo -e "vmess://$(echo '{"add":"'$servip'","aid":"0","host":"'$vm_name'","id":"'$uuid'","net":"ws","path":"'$ws_path'","port":"'$vm_port'","ps":"'$tag'","tls":"'$tlsw'","sni":"'$vm_name'","type":"none","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#vmess-tcp
elif grep -q "vmess" "$file" && grep -q "tcp" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
tls=$(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log)
if [[ $tls == 'tls' ]]; then
tls=true 
tlst=tls
else
tls=false 
tlst=''
fi
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)
vm_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vm_port-vmess-tcp
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vm_port,
            "tag": "$tag",
            "tls": {
                "enabled": $tls,
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: vmess
  server: $servip                        
  port: $vm_port                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: $tls

EOF
echo -e "vmess://$(echo '{"add":"'$servip'","aid":"0","id":"'$uuid'","net":"tcp","port":"'$vm_port'","ps":"'$tag'","tls":"'$tlst'","type":"none","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#vless-tcp
elif ! grep -q "xhttp" "$file" && grep -q "vless" "$file" && grep -q "tcp" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
tls=$(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log)
if [[ $tls == 'tls' ]]; then
tls=true 
tlst=tls
else
tls=false 
tlst=''
fi
uuid=$(jq -r '.settings.clients[0].id' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vl_port-vless-tcp
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vl_port,
            "tag": "$tag",
            "tls": {
                "enabled": $tls,
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: vless
  server: $servip                       
  port: $vl_port                                     
  uuid: $uuid     
  udp: true
  tls: $tls

EOF
echo "vless://$uuid@$servip:$vl_port?type=tcp&security=$tlst#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#trojan-tcp-tls
elif grep -q "trojan" "$file" && grep -q "tcp" "$file" && grep -q "keyFile" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
password=$(jq -r '.settings.clients[0].password' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vl_port-trojan-tcp-tls
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vl_port,
            "tag": "$tag",
            "tls": {
                "enabled": true,
                "insecure": false
            },
            "type": "trojan",
            "password": "$password"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: trojan
  server: $servip                       
  port: $vl_port                                     
  password: $password    
  udp: true
  sni: $servip
  skip-cert-verify: false

EOF
echo "trojan://$password@$servip:$vl_port?security=tls&type=tcp#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#trojan-ws-tls
elif grep -q "trojan" "$file" && grep -q "ws" "$file" && grep -q "keyFile" "$file"; then
ws_path=$(jq -r '.streamSettings.wsSettings.path' /usr/local/pxd/bin/${i}.log)
vm_name=$(jq -r '.streamSettings.wsSettings.headers.Host' /usr/local/pxd/bin/${i}.log)
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
tls=$(jq -r '.streamSettings.security' /usr/local/pxd/bin/${i}.log)
[[ $tls == 'tls' ]] && tls=true || tls=false
password=$(jq -r '.settings.clients[0].password' /usr/local/pxd/bin/${i}.log)
vl_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
tag=$vl_port-trojan-ws-tls
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
            "server": "$servip",
            "server_port": $vl_port,
            "tag": "$tag",
            "tls": {
                "enabled": $tls,
                "insecure": false
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$vm_name"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "trojan",
            "password": "$password"
        },
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: trojan
  server: $servip                       
  port: $vl_port                                     
  password: $password    
  udp: true
  sni: $servip
  skip-cert-verify: false
  network: ws                 
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $vm_name

EOF
echo "trojan://$password@$servip:$vl_port?security=tls&type=ws&path=$ws_path&host=$vm_name#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl

#shadowsocks-tcp
elif grep -q "shadowsocks" "$file" && grep -q "tcp" "$file"; then
[[ -n $ymip ]] && servip=$ymip || servip=$xip1
password=$(jq -r '.settings.password' /usr/local/pxd/bin/${i}.log)
vm_port=$(jq -r '.port' /usr/local/pxd/bin/${i}.log)
ssmethod=$(jq -r '.settings.method' /usr/local/pxd/bin/${i}.log)
tag=$vm_port-ss-tcp
cat > /usr/local/pxd/bin/sb${i}.log <<EOF

{
      "type": "shadowsocks",
      "tag": "$tag",
      "server": "$servip",
      "server_port": $vm_port,
      "method": "$ssmethod",
      "password": "$password"
},
EOF

cat > /usr/local/pxd/bin/cl${i}.log <<EOF

- name: $tag                         
  type: ss
  server: $servip                        
  port: $vm_port                                     
  password: $password
  cipher: $ssmethod
  udp: true

EOF
echo -e "ss://$ssmethod:$password@$servip:$vm_port#$tag" >>/usr/local/pxd/bin/jhsub.txt
pxd_sb_cl
fi
else
red "当前pxd未设置有效的节点配置" && exit
fi
done

argopid
argoprotocol=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .protocol' /usr/local/pxd/bin/config.json 2>/dev/null)
uuid=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].id' /usr/local/pxd/bin/config.json 2>/dev/null)
ws_path=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.wsSettings.path' /usr/local/pxd/bin/config.json 2>/dev/null)
argotls=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.security' /usr/local/pxd/bin/config.json 2>/dev/null)
argolsym=$(cat /usr/local/pxd/argo.log 2>/dev/null | grep -a trycloudflare.com | awk 'NR==2{print}' | awk -F// '{print $2}' | awk '{print $1}')
if [[ -n $(ps -e | grep -w $ls 2>/dev/null) ]] && [[ -f /usr/local/pxd/pxdargoport.log ]] && [[ $argoprotocol =~ vless|vmess ]] && [[ ! "$argotls" = "tls" ]]; then
if [[ $argoprotocol = vless ]]; then
#vless-ws-tls-argo临时
cat > /usr/local/pxd/bin/sbvltargo.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8443,
            "tag": "vl-tls-argo临时-8443",
            "tls": {
                "enabled": true,
                "server_name": "$argolsym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argolsym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvltargo.log <<EOF

- name: vl-tls-argo临时-8443                         
  type: vless
  server: $cdnargo                       
  port: 8443                                     
  uuid: $uuid     
  udp: true
  tls: true
  network: ws
  servername: $argolsym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argolsym 

EOF

#vless-ws-argo临时
cat > /usr/local/pxd/bin/sbvlargo.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8880,
            "tag": "vl-argo临时-8880",
            "tls": {
                "enabled": false,
                "server_name": "$argolsym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argolsym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvlargo.log <<EOF

- name: vl-argo临时-8880                         
  type: vless
  server: $cdnargo                       
  port: 8880                                     
  uuid: $uuid     
  udp: true
  tls: false
  network: ws
  servername: $argolsym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argolsym 

EOF
sed -i "/#_0/r /usr/local/pxd/bin/clvltargo.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vl-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vl-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vl-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_0/r /usr/local/pxd/bin/clvlargo.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vl-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vl-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vl-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvltargo.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vl-tls-argo临时-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vl-tls-argo临时-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvlargo.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vl-argo临时-8880\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vl-argo临时-8880\"," /usr/local/pxd/bin/sbox.json
echo "vless://$uuid@$cdnargo:8880?type=ws&security=none&path=$ws_path&host=$argolsym#vl-argo临时-8880" >>/usr/local/pxd/bin/jhsub.txt
echo "vless://$uuid@$cdnargo:8443?type=ws&security=tls&path=$ws_path&host=$argolsym#vl-tls-argo临时-8443" >>/usr/local/pxd/bin/jhsub.txt

elif [[ $argoprotocol = vmess ]]; then
#vmess-ws-tls-argo临时
cat > /usr/local/pxd/bin/sbvmtargo.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8443,
            "tag": "vm-tls-argo临时-8443",
            "tls": {
                "enabled": true,
                "server_name": "$argolsym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argolsym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvmtargo.log <<EOF

- name: vm-tls-argo临时-8443                        
  type: vmess
  server: $cdnargo                        
  port: 8443                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: true
  network: ws
  servername: $argolsym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argolsym

EOF

#vmess-ws-argo临时
cat > /usr/local/pxd/bin/sbvmargo.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8880,
            "tag": "vm-argo临时-8880",
            "tls": {
                "enabled": false,
                "server_name": "$argolsym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argolsym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvmargo.log <<EOF

- name: vm-argo临时-8880                         
  type: vmess
  server: $cdnargo                       
  port: 8880                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: false
  network: ws
  servername: $argolsym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argolsym

EOF
sed -i "/#_0/r /usr/local/pxd/bin/clvmtargo.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vm-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vm-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vm-tls-argo临时-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_0/r /usr/local/pxd/bin/clvmargo.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vm-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vm-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vm-argo临时-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvmtargo.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vm-tls-argo临时-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vm-tls-argo临时-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvmargo.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vm-argo临时-8880\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vm-argo临时-8880\"," /usr/local/pxd/bin/sbox.json
echo -e "vmess://$(echo '{"add":"'$cdnargo'","aid":"0","host":"'$argolsym'","id":"'$uuid'","net":"ws","path":"'$ws_path'","port":"8880","ps":"vm-argo临时-8880","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
echo -e "vmess://$(echo '{"add":"'$cdnargo'","aid":"0","host":"'$argolsym'","id":"'$uuid'","net":"ws","path":"'$ws_path'","port":"8443","ps":"vm-tls-argo临时-8443","tls":"tls","sni":"'$argolsym'","type":"none","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
fi
fi

argoprotocol=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .protocol' /usr/local/pxd/bin/config.json 2>/dev/null)
uuid=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].id' /usr/local/pxd/bin/config.json 2>/dev/null)
ws_path=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.wsSettings.path' /usr/local/pxd/bin/config.json 2>/dev/null)
argotls=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.security' /usr/local/pxd/bin/config.json 2>/dev/null)
argoym=$(cat /usr/local/pxd/pxdargoym.log 2>/dev/null)
if [[ -n $(ps -e | grep -w $ym 2>/dev/null) ]] && [[ -f /usr/local/pxd/pxdargoymport.log ]] && [[ $argoprotocol =~ vless|vmess ]] && [[ ! "$argotls" = "tls" ]]; then
if [[ $argoprotocol = vless ]]; then
#vless-ws-tls-argo固定
cat > /usr/local/pxd/bin/sbvltargoym.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8443,
            "tag": "vl-tls-argo固定-8443",
            "tls": {
                "enabled": true,
                "server_name": "$argoym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argoym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvltargoym.log <<EOF

- name: vl-tls-argo固定-8443                         
  type: vless
  server: $cdnargo                       
  port: 8443                                     
  uuid: $uuid     
  udp: true
  tls: true
  network: ws
  servername: $argoym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argoym 

EOF

#vless-ws-argo固定
cat > /usr/local/pxd/bin/sbvlargoym.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8880,
            "tag": "vl-argo固定-8880",
            "tls": {
                "enabled": false,
                "server_name": "$argoym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argoym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vless",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvlargoym.log <<EOF

- name: vl-argo固定-8880                         
  type: vless
  server: $cdnargo                       
  port: 8880                                     
  uuid: $uuid     
  udp: true
  tls: false
  network: ws
  servername: $argoym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argoym 

EOF
sed -i "/#_0/r /usr/local/pxd/bin/clvltargoym.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vl-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vl-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vl-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_0/r /usr/local/pxd/bin/clvlargoym.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vl-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vl-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vl-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvltargoym.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vl-tls-argo固定-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vl-tls-argo固定-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvlargoym.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vl-argo固定-8880\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vl-argo固定-8880\"," /usr/local/pxd/bin/sbox.json
echo "vless://$uuid@$cdnargo:8880?type=ws&security=none&path=$ws_path&host=$argoym#vl-argo临时-8880" >>/usr/local/pxd/bin/jhsub.txt
echo "vless://$uuid@$cdnargo:8443?type=ws&security=tls&path=$ws_path&host=$argoym#vl-tls-argo临时-8443" >>/usr/local/pxd/bin/jhsub.txt

elif [[ $argoprotocol = vmess ]]; then
#vmess-ws-tls-argo固定
cat > /usr/local/pxd/bin/sbvmtargoym.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8443,
            "tag": "vm-tls-argo固定-8443",
            "tls": {
                "enabled": true,
                "server_name": "$argoym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argoym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvmtargoym.log <<EOF

- name: vm-tls-argo固定-8443                        
  type: vmess
  server: $cdnargo                        
  port: 8443                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: true
  network: ws
  servername: $argoym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argoym

EOF

#vmess-ws-argo固定
cat > /usr/local/pxd/bin/sbvmargoym.log <<EOF

{
            "server": "$cdnargo",
            "server_port": 8880,
            "tag": "vm-argo固定-8880",
            "tls": {
                "enabled": false,
                "server_name": "$argoym",
                "insecure": false,
                "utls": {
                    "enabled": true,
                    "fingerprint": "chrome"
                }
            },
            "transport": {
                "headers": {
                    "Host": [
                        "$argoym"
                    ]
                },
                "path": "$ws_path",
                "type": "ws"
            },
            "type": "vmess",
            "security": "auto",
            "uuid": "$uuid"
        },
EOF

cat > /usr/local/pxd/bin/clvmargoym.log <<EOF

- name: vm-argo固定-8880                         
  type: vmess
  server: $cdnargo                       
  port: 8880                                     
  uuid: $uuid       
  alterId: 0
  cipher: auto
  udp: true
  tls: false
  network: ws
  servername: $argoym                    
  ws-opts:
    path: "$ws_path"                             
    headers:
      Host: $argoym

EOF
sed -i "/#_0/r /usr/local/pxd/bin/clvmtargoym.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vm-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vm-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vm-tls-argo固定-8443" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_0/r /usr/local/pxd/bin/clvmargoym.log" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_1/ i\\    - vm-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_2/ i\\    - vm-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/#_3/ i\\    - vm-argo固定-8880" /usr/local/pxd/bin/clmi.yaml
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvmtargoym.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vm-tls-argo固定-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vm-tls-argo固定-8443\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_0/r /usr/local/pxd/bin/sbvmargoym.log" /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_1/ i\\ \"vm-argo固定-8880\"," /usr/local/pxd/bin/sbox.json
sed -i "/\/\/_2/ i\\ \"vm-argo固定-8880\"," /usr/local/pxd/bin/sbox.json
echo -e "vmess://$(echo '{"add":"'$cdnargo'","aid":"0","host":"'$argoym'","id":"'$uuid'","net":"ws","path":"'$ws_path'","port":"8880","ps":"vm-argo固定-8880","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
echo -e "vmess://$(echo '{"add":"'$cdnargo'","aid":"0","host":"'$argoym'","id":"'$uuid'","net":"ws","path":"'$ws_path'","port":"8443","ps":"vm-tls-argo固定-8443","tls":"tls","sni":"'$argoym'","type":"none","v":"2"}' | base64 -w 0)" >>/usr/local/pxd/bin/jhsub.txt
fi
fi
line=$(grep -B1 "//_1" /usr/local/pxd/bin/sbox.json | grep -v "//_1")
new_line=$(echo "$line" | sed 's/,//g')
sed -i "/^$line$/s/.*/$new_line/g" /usr/local/pxd/bin/sbox.json
sed -i '/\/\/_0\|\/\/_1\|\/\/_2/d' /usr/local/pxd/bin/sbox.json
sed -i '/#_0\|#_1\|#_2\|#_3/d' /usr/local/pxd/bin/clmi.yaml
find /usr/local/pxd/bin -type f -name "*.log" -delete
baseurl=$(base64 -w 0 < /usr/local/pxd/bin/jhsub.txt 2>/dev/null)
v2sub=$(cat /usr/local/pxd/bin/jhsub.txt 2>/dev/null)
echo "$v2sub" > /usr/local/pxd/bin/jhsub.txt
}

inspxdwpph(){
ins(){
if [ ! -e /usr/local/pxd/pxdwpph ]; then
case $(uname -m) in
aarch64) cpu=arm64;;
x86_64) cpu=amd64;;
esac
curl -L -o /usr/local/pxd/pxdwpph -# --retry 2 --insecure https://raw.githubusercontent.com/ytjk/pxd/main/xuiwpph_$cpu
chmod +x /usr/local/pxd/pxdwpph
fi
if [[ -n $(ps -e | grep pxdwpph) ]]; then
kill -15 $(cat /usr/local/pxd/pxdwpphid.log 2>/dev/null) >/dev/null 2>&1
fi
v4v6
if [[ -n $v4 ]]; then
sw46=4
else
red "IPV4不存在，确保安装过WARP-IPV4模式"
sw46=6
fi
echo
readp "设置WARP-plus-Socks5端口（回车跳过端口默认40000）：" port
if [[ -z $port ]]; then
port=40000
until [[ -z $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") && -z $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] 
do
[[ -n $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") || -n $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] && yellow "\n端口被占用，请重新输入端口" && readp "自定义端口:" port
done
else
until [[ -z $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") && -z $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]]
do
[[ -n $(ss -tunlp | grep -w udp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") || -n $(ss -tunlp | grep -w tcp | awk '{print $5}' | sed 's/.*://g' | grep -w "$port") ]] && yellow "\n端口被占用，请重新输入端口" && readp "自定义端口:" port
done
fi
}
unins(){
kill -15 $(cat /usr/local/pxd/pxdwpphid.log 2>/dev/null) >/dev/null 2>&1
rm -rf /usr/local/pxd/pxdwpph.log /usr/local/pxd/pxdwpphid.log
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdwpphid.log/d' /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
}
echo
yellow "1：重置启用WARP-plus-Socks5本地Warp代理模式"
yellow "2：重置启用WARP-plus-Socks5多地区Psiphon代理模式"
yellow "3：停止WARP-plus-Socks5代理模式"
yellow "0：返回上层"
readp "请选择【0-3】：" menu
if [ "$menu" = "1" ]; then
ins
nohup setsid /usr/local/pxd/pxdwpph -b 127.0.0.1:$port -$sw46 --endpoint 162.159.192.1:2408 >/dev/null 2>&1 & echo "$!" > /usr/local/pxd/pxdwpphid.log
green "申请IP中……请稍等……" && sleep 20
resv1=$(curl -s --socks5 localhost:$port icanhazip.com)
resv2=$(curl -sx socks5h://localhost:$port icanhazip.com)
if [[ -z $resv1 && -z $resv2 ]]; then
red "WARP-plus-Socks5的IP获取失败" && unins && exit
else
echo "/usr/local/pxd/pxdwpph -b 127.0.0.1:$port -$sw46 --endpoint 162.159.192.1:2408 >/dev/null 2>&1" > /usr/local/pxd/pxdwpph.log
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdwpphid.log/d' /tmp/crontab.tmp
echo '@reboot sleep 10 && /bin/bash -c "nohup setsid $(cat /usr/local/pxd/pxdwpph.log 2>/dev/null) & pid=\$! && echo \$pid > /usr/local/pxd/pxdwpphid.log"' >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "WARP-plus-Socks5的IP获取成功，可进行Socks5代理分流"
fi
elif [ "$menu" = "2" ]; then
ins
echo '
奥地利（AT）
澳大利亚（AU）
比利时（BE）
保加利亚（BG）
加拿大（CA）
瑞士（CH）
捷克 (CZ)
德国（DE）
丹麦（DK）
爱沙尼亚（EE）
西班牙（ES）
芬兰（FI）
法国（FR）
英国（GB）
克罗地亚（HR）
匈牙利 (HU)
爱尔兰（IE）
印度（IN）
意大利 (IT)
日本（JP）
立陶宛（LT）
拉脱维亚（LV）
荷兰（NL）
挪威 (NO)
波兰（PL）
葡萄牙（PT）
罗马尼亚 (RO)
塞尔维亚（RS）
瑞典（SE）
新加坡 (SG)
斯洛伐克（SK）
美国（US）
'
readp "可选择国家地区（输入末尾两个大写字母，如美国，则输入US）：" guojia
nohup setsid /usr/local/pxd/pxdwpph -b 127.0.0.1:$port --cfon --country $guojia -$sw46 --endpoint 162.159.192.1:2408 >/dev/null 2>&1 & echo "$!" > /usr/local/pxd/pxdwpphid.log
green "申请IP中……请稍等……" && sleep 20
resv1=$(curl -s --socks5 localhost:$port icanhazip.com)
resv2=$(curl -sx socks5h://localhost:$port icanhazip.com)
if [[ -z $resv1 && -z $resv2 ]]; then
red "WARP-plus-Socks5的IP获取失败，尝试换个国家地区吧" && unins && exit
else
echo "/usr/local/pxd/pxdwpph -b 127.0.0.1:$port --cfon --country $guojia -$sw46 --endpoint 162.159.192.1:2408 >/dev/null 2>&1" > /usr/local/pxd/pxdwpph.log
crontab -l 2>/dev/null > /tmp/crontab.tmp
sed -i '/pxdwpphid.log/d' /tmp/crontab.tmp
echo '@reboot sleep 10 && /bin/bash -c "nohup setsid $(cat /usr/local/pxd/pxdwpph.log 2>/dev/null) & pid=\$! && echo \$pid > /usr/local/pxd/pxdwpphid.log"' >> /tmp/crontab.tmp
crontab /tmp/crontab.tmp >/dev/null 2>&1
rm /tmp/crontab.tmp
green "WARP-plus-Socks5的IP获取成功，可进行Socks5代理分流"
fi
elif [ "$menu" = "3" ]; then
unins && green "已停止WARP-plus-Socks5代理功能"
else
show_menu
fi
}

sbsm(){
echo
green "关注甬哥YouTube频道：https://youtube.com/@ygkkk?sub_confirmation=1 了解最新代理协议与翻墙动态"
echo
blue "pxd脚本视频教程：https://www.youtube.com/playlist?list=PLMgly2AulGG_Affv6skQXWnVqw7XWiPwJ"
echo
blue "pxd脚本博客说明：https://ygkkk.blogspot.com/2023/05/reality-xui-chatgpt.html"
echo
blue "pxd脚本项目地址：https://github.com/ytjk/pxd（上游：https://github.com/yonggekkk/x-ui-yg）"
echo
}

show_menu(){
clear
white "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
white "pxd 轻量面板脚本（进程名 pxd，适用于 LXC 容器）"
white "基于甬哥 x-ui-yg 修改：github.com/yonggekkk/x-ui-yg"
white "本项目地址：github.com/ytjk/pxd"
white "pxd脚本快捷方式：pxd"
red "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" 
green " 1. 一键安装 pxd"
green " 2. 删除卸载 pxd"
echo "----------------------------------------------------------------------------------"
green " 3. 其他设置 【Argo固定临时隧道、生成本地IP订阅链接、设置hy2协议多端口跳跃】"
green " 4. 变更 pxd 面板设置 【用户名密码、登录端口、根路径、还原面板】"
green " 5. 关闭、重启 pxd"
green " 6. 更新 pxd 脚本"
echo "----------------------------------------------------------------------------------"
green " 7. 更新并查看聚合通用节点、clash-meta与sing-box客户端配置及订阅链接"
green " 8. 查看 pxd 运行日志"
green " 9. 一键原版BBR+FQ加速"
green "10. 管理 Acme 申请域名证书"
green "11. 管理 Warp 查看本地Netflix、ChatGPT解锁情况"
green "12. 添加WARP-plus-Socks5代理模式 【本地Warp/多地区Psiphon-VPN】"
green "13. 刷新IP配置及参数显示"
echo "----------------------------------------------------------------------------------"
green "14. pxd脚本使用说明书"
echo "----------------------------------------------------------------------------------"
green " 0. 退出脚本"
red "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" 
insV=$(cat /usr/local/pxd/v 2>/dev/null)
latestV=$(curl -sL https://raw.githubusercontent.com/ytjk/pxd/main/version | awk -F "更新内容" '{print $1}' | head -n 1)
if [[ -f /usr/local/pxd/v ]]; then
if [ "$insV" = "$latestV" ]; then
echo -e "当前 pxd 脚本最新版：${bblue}${insV}${plain} (已安装)"
else
echo -e "当前 pxd 脚本版本号：${bblue}${insV}${plain}"
echo -e "检测到最新 pxd 脚本版本号：${yellow}${latestV}${plain} (可选择6进行更新)"
echo -e "${yellow}$(curl -sL https://raw.githubusercontent.com/ytjk/pxd/main/version)${plain}"
fi
else
echo -e "当前 pxd 脚本版本号：${bblue}${latestV}${plain}"
echo -e "请先选择 1 ，安装 pxd 脚本"
fi
red "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" 
echo -e "VPS状态如下："
echo -e "系统:$blue$op$plain  \c";echo -e "内核:$blue$version$plain  \c";echo -e "处理器:$blue$cpu$plain  \c";echo -e "虚拟化:$blue$vi$plain  \c";echo -e "BBR算法:$blue$bbr$plain"
v4v6
if [[ "$v6" == "2a09"* ]]; then
w6="【WARP】"
fi
if [[ "$v4" == "104.28"* ]]; then
w4="【WARP】"
fi
if [[ -z $v4 ]]; then
vps_ipv4='无IPV4'      
vps_ipv6="$v6"
location="$v6dq"
elif [[ -n $v4 && -n $v6 ]]; then
vps_ipv4="$v4"    
vps_ipv6="$v6"
location="$v4dq"
else
vps_ipv4="$v4"    
vps_ipv6='无IPV6'
location="$v4dq"
fi
echo -e "本地IPV4地址：$blue$vps_ipv4$w4$plain   本地IPV6地址：$blue$vps_ipv6$w6$plain"
echo -e "服务器地区：$blue$location$plain"
echo "------------------------------------------------------------------------------------"
if [[ -n $(ps -e | grep pxdwpph) ]]; then
s5port=$(cat /usr/local/pxd/pxdwpph.log 2>/dev/null | awk '{print $3}'| awk -F":" '{print $NF}')
s5gj=$(cat /usr/local/pxd/pxdwpph.log 2>/dev/null | awk '{print $6}')
case "$s5gj" in
AT) showgj="奥地利" ;;
AU) showgj="澳大利亚" ;;
BE) showgj="比利时" ;;
BG) showgj="保加利亚" ;;
CA) showgj="加拿大" ;;
CH) showgj="瑞士" ;;
CZ) showgj="捷克" ;;
DE) showgj="德国" ;;
DK) showgj="丹麦" ;;
EE) showgj="爱沙尼亚" ;;
ES) showgj="西班牙" ;;
FI) showgj="芬兰" ;;
FR) showgj="法国" ;;
GB) showgj="英国" ;;
HR) showgj="克罗地亚" ;;
HU) showgj="匈牙利" ;;
IE) showgj="爱尔兰" ;;
IN) showgj="印度" ;;
IT) showgj="意大利" ;;
JP) showgj="日本" ;;
LT) showgj="立陶宛" ;;
LV) showgj="拉脱维亚" ;;
NL) showgj="荷兰" ;;
NO) showgj="挪威" ;;
PL) showgj="波兰" ;;
PT) showgj="葡萄牙" ;;
RO) showgj="罗马尼亚" ;;
RS) showgj="塞尔维亚" ;;
SE) showgj="瑞典" ;;
SG) showgj="新加坡" ;;
SK) showgj="斯洛伐克" ;;
US) showgj="美国" ;;
esac
grep -q "country" /usr/local/pxd/pxdwpph.log 2>/dev/null && s5ms="多地区Psiphon代理模式 (端口:$s5port  国家:$showgj)" || s5ms="本地Warp代理模式 (端口:$s5port)"
echo -e "WARP-plus-Socks5状态：$blue已启动 $s5ms$plain"
else
echo -e "WARP-plus-Socks5状态：$blue未启动$plain"
fi
echo "------------------------------------------------------------------------------------"
argopid
if [[ -n $(ps -e | grep -w $ym 2>/dev/null) || -n $(ps -e | grep -w $ls 2>/dev/null) ]]; then
if [[ -f /usr/local/pxd/pxdargoport.log ]]; then
argoprotocol=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .protocol' /usr/local/pxd/bin/config.json)
echo -e "Argo临时隧道状态：$blue已启动 【监听$yellow${argoprotocol}-ws$plain$blue节点的端口:$plain$yellow$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)$plain$blue】$plain$plain"
argotro=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].password' /usr/local/pxd/bin/config.json)
argoss=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.password' /usr/local/pxd/bin/config.json)
argouuid=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].id' /usr/local/pxd/bin/config.json)
argopath=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.wsSettings.path' /usr/local/pxd/bin/config.json)
if [[ ! $argouuid = "null" ]]; then
argoma=$argouuid
elif [[ ! $argoss = "null" ]]; then
argoma=$argoss
else
argoma=$argotro
fi
argotls=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.security' /usr/local/pxd/bin/config.json)
if [[ -n $argouuid ]]; then
if [[ "$argotls" = "tls" ]]; then
echo -e "错误反馈：$red面板创建的ws节点开启了tls，不支持Argo，请在面板对应的节点中关闭tls$plain"
else
echo -e "Argo密码/UUID：$blue$argoma$plain"
echo -e "Argo路径path：$blue$argopath$plain"
argolsym=$(cat /usr/local/pxd/argo.log 2>/dev/null | grep -a trycloudflare.com | awk 'NR==2{print}' | awk -F// '{print $2}' | awk '{print $1}')
[[ $(echo "$argolsym" | grep -w "api.trycloudflare.com/tunnel") ]] && argolsyms='生成失败，请重置' || argolsyms=$argolsym
echo -e "Argo临时域名：$blue$argolsyms$plain"
fi
else
echo -e "错误反馈：$red面板尚未创建一个端口为$yellow$(cat /usr/local/pxd/pxdargoport.log 2>/dev/null)$plain$red的ws节点，推荐vmess-ws$plain$plain"
fi
fi
if [[ -f /usr/local/pxd/pxdargoymport.log && -f /usr/local/pxd/pxdargoport.log ]]; then
echo "--------------------------"
fi
if [[ -f /usr/local/pxd/pxdargoymport.log ]]; then
argoprotocol=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .protocol' /usr/local/pxd/bin/config.json)
echo -e "Argo固定隧道状态：$blue已启动 【监听$yellow${argoprotocol}-ws$plain$blue节点的端口:$plain$yellow$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)$plain$blue】$plain$plain"
argotro=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].password' /usr/local/pxd/bin/config.json)
argoss=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.password' /usr/local/pxd/bin/config.json)
argouuid=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .settings.clients[0].id' /usr/local/pxd/bin/config.json)
argopath=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.wsSettings.path' /usr/local/pxd/bin/config.json)
if [[ ! $argouuid = "null" ]]; then
argoma=$argouuid
elif [[ ! $argoss = "null" ]]; then
argoma=$argoss
else
argoma=$argotro
fi
argotls=$(jq -r --arg port "$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)" '.inbounds[] | select(.port == ($port | tonumber)) | .streamSettings.security' /usr/local/pxd/bin/config.json)
if [[ -n $argouuid ]]; then
if [[ "$argotls" = "tls" ]]; then
echo -e "错误反馈：$red面板创建的ws节点开启了tls，不支持Argo，请在面板对应的节点中关闭tls$plain"
else
echo -e "Argo密码/UUID：$blue$argoma$plain"
echo -e "Argo路径path：$blue$argopath$plain"
echo -e "Argo固定域名：$blue$(cat /usr/local/pxd/pxdargoym.log 2>/dev/null)$plain"
fi
else
echo -e "错误反馈：$red面板尚未创建一个端口为$yellow$(cat /usr/local/pxd/pxdargoymport.log 2>/dev/null)$plain$red的ws节点，推荐vmess-ws$plain$plain"
fi
fi
else
echo -e "Argo状态：$blue未启动$plain"
fi
echo "------------------------------------------------------------------------------------"
show_status
echo "------------------------------------------------------------------------------------"
acp=$(/usr/local/pxd/pxd setting -show 2>/dev/null)
if [[ -n $acp ]]; then
if [[ $acp == *admin*  ]]; then
red "pxd出错，请选择4重置用户名密码或者卸载重装pxd"
else
xpath=$(echo $acp | awk '{print $8}')
xport=$(echo $acp | awk '{print $6}')
xip1=$(cat /usr/local/pxd/xip 2>/dev/null | sed -n 1p)
xip2=$(cat /usr/local/pxd/xip 2>/dev/null | sed -n 2p)
temp=$(systemctl is-active pxd 2>/dev/null | grep -w active)
if [[ x"${temp}" == x"active" ]]; then
if [ -s /usr/local/pxd/subport.log ]; then
showsubport=$(cat /usr/local/pxd/subport.log)
if ps -ef 2>/dev/null | grep "$showsubport" | grep -v grep >/dev/null; then
showsubtoken=$(cat /usr/local/pxd/subtoken.log 2>/dev/null)
suburl="$xip1:$showsubport/$showsubtoken"
echo "Clash/Mihomo本地IP订阅地址：http://$suburl/clmi.yaml"
echo "Sing-box本地IP订阅地址：http://$suburl/sbox.json"
echo "聚合协议本地IP订阅地址：http://$suburl/jhsub.txt"
echo "------------------------------------------------------------------------------------"
fi
fi
fi
if [ "$xpath" == "/" ]; then
pathk="$sred【严重安全提示: 请进入面板设置，添加url根路径】$plain"
fi
echo -e "pxd登录信息如下："
echo -e "$blue$acp$pathk$plain" 
if [[ -n $xip2 ]]; then
pxdmb="http://${xip1}:${xport}${xpath} 或者 http://${xip2}:${xport}${xpath}"
else
pxdmb="http://${xip1}:${xport}${xpath}"
fi
echo -e "$blue登录地址(裸IP泄露模式-非安全)：$pxdmb$plain"
if [[ -f /root/ygkkkca/ca.log ]]; then
echo -e "$blue登录地址(域名或IP加密模式-安全)：https://$(cat /root/ygkkkca/ca.log 2>/dev/null):${xport}${xpath}$plain"
else
echo -e "$sred强烈建议申请IP或域名证书并开启域名(https)登录方式，以确保面板数据安全$plain"
fi
fi
else
echo -e "pxd登录信息如下："
echo -e "$red未安装pxd，无显示$plain"
fi
red "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" 
echo
readp "请输入数字【0-14】:" Input
case "$Input" in     
 1 ) check_uninstall && pxdinstall;;
 2 ) check_install && uninstall;;
 3 ) check_install && changeserv;;
 4 ) check_install && pxdchange;;
 5 ) check_install && pxdrestop;;
 6 ) check_install && update;;
 7 ) check_install && sharesub;;
 8 ) check_install && show_log;;
 9 ) bbr;;
 10  ) acme;;
 11 ) cfwarp;;
 12 ) check_install && inspxdwpph;;
 13 ) check_install && showpxdip && show_menu;;
 14 ) sbsm;;
 * ) exit 
esac
}
show_menu
