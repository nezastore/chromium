#!/bin/bash

# ==========================================================
# Skrip Auto-Install Chromium via Docker (Multi-OS Support)
# Repositori Utama: https://github.com/nezastore/chromium
# Mendukung: Ubuntu, Debian, CentOS, Rocky Linux, AlmaLinux
# ==========================================================

# Bersihkan layar sebelum memulai
clear

# Menampilkan Banner Awal (Bisa Diganti Sesuai Kebutuhan)
echo -e "\e[36m"
cat << "EOF"
 _   _ _____ _____    _    ____ _____ ___  ____  _____ 
| \ | | ____|__  /   / \  / ___|_   _/ _ \|  _ \| ____|
|  \| |  _|   / /   / _ \ \___ \ | || | | | |_) |  _|  
| |\  | |___ / /_  / ___ \ ___) || || |_| |  _ <| |___ 
|_| \_|_____/____|/_/   \_\____/ |_| \___/|_| \_\_____|
                                                       
EOF
echo -e "\e[0m"
echo -e "\e[34m[INFO]\e[0m Memulai proses instalasi Chromium secara otomatis..."
sleep 2

# Fungsi untuk memeriksa apakah skrip dijalankan sebagai root
check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo -e "\e[31m[ERROR]\e[0m Skrip ini harus dijalankan sebagai root (Gunakan 'sudo su')."
        exit 1
    fi
}

# Fungsi deteksi OS dan Package Manager
detect_os() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
    else
        echo -e "\e[31m[ERROR]\e[0m OS tidak dapat dideteksi. Keluar..."
        exit 1
    fi

    if command -v apt &> /dev/null; then
        PKG_MANAGER="apt"
    elif command -v dnf &> /dev/null; then
        PKG_MANAGER="dnf"
    elif command -v yum &> /dev/null; then
        PKG_MANAGER="yum"
    else
        echo -e "\e[31m[ERROR]\e[0m Package manager tidak didukung (Bukan APT/YUM/DNF). Keluar..."
        exit 1
    fi
    echo -e "\e[34m[INFO]\e[0m Mendeteksi OS: \e[33m$OS\e[0m | Package Manager: \e[33m$PKG_MANAGER\e[0m"
}

# Fungsi untuk menginstal Docker sesuai dengan OS secara silent (tanpa output berantakan)
install_docker() {
    echo -e "\e[34m[INFO]\e[0m Menginstal mesin Docker (proses ini memakan waktu beberapa menit)..."
    
    if [ "$PKG_MANAGER" == "apt" ]; then
        sudo apt update -y >/dev/null 2>&1
        sudo apt upgrade -y >/dev/null 2>&1
        for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
            sudo apt-get remove -y $pkg >/dev/null 2>&1
        done
        sudo apt install -y apt-transport-https ca-certificates curl software-properties-common >/dev/null 2>&1
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add - >/dev/null 2>&1
        sudo add-apt-repository "deb [arch=amd64] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" -y >/dev/null 2>&1
        sudo apt update -y >/dev/null 2>&1
        sudo apt install -y docker-ce >/dev/null 2>&1 || { echo -e "\e[31m[ERROR]\e[0m Gagal instal Docker (APT)"; exit 1; }

    elif [ "$PKG_MANAGER" == "dnf" ] || [ "$PKG_MANAGER" == "yum" ]; then
        sudo $PKG_MANAGER update -y >/dev/null 2>&1
        sudo $PKG_MANAGER remove -y docker docker-client docker-client-latest docker-common docker-latest docker-latest-logrotate docker-logrotate docker-engine >/dev/null 2>&1
        sudo $PKG_MANAGER install -y $PKG_MANAGER-utils >/dev/null 2>&1
        sudo $PKG_MANAGER-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo >/dev/null 2>&1
        sudo $PKG_MANAGER install -y docker-ce docker-ce-cli containerd.io >/dev/null 2>&1 || { echo -e "\e[31m[ERROR]\e[0m Gagal instal Docker (YUM/DNF)"; exit 1; }
    fi

    sudo systemctl start docker >/dev/null 2>&1
    sudo systemctl enable docker >/dev/null 2>&1
    echo -e "\e[32m[SUCCESS]\e[0m Docker diinstal dan diaktifkan."
}

# Fungsi untuk memeriksa dan menginstal Docker Compose secara silent
install_docker_compose() {
    if ! command -v docker-compose &> /dev/null; then
        echo -e "\e[34m[INFO]\e[0m Menginstal Docker Compose..."
        sudo curl -sL "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
        sudo chmod +x /usr/local/bin/docker-compose
        echo -e "\e[32m[SUCCESS]\e[0m Docker Compose diinstal."
    else
        echo -e "\e[32m[SUCCESS]\e[0m Docker Compose sudah terinstal."
    fi
}

# ---------------------------- #
# Eksekusi Persiapan Sistem
# ---------------------------- #
check_root
detect_os

if ! command -v docker &> /dev/null; then
    install_docker
else
    echo -e "\e[32m[SUCCESS]\e[0m Docker sudah terinstal."
fi

install_docker_compose

# Sinkronisasi Zona Waktu
TIMEZONE=$(timedatectl | grep "Time zone" | awk '{print $3}')
if [ -z "$TIMEZONE" ]; then
    TIMEZONE="Asia/Jakarta"
fi
echo -e "\e[34m[INFO]\e[0m Mensinkronkan zona waktu ke: $TIMEZONE"

# Membuat kredenial login secara acak
CUSTOM_USER=$(openssl rand -hex 4)
PASSWORD=$(openssl rand -hex 12)

# Siapkan Direktori & Konfigurasi Docker
echo -e "\e[34m[INFO]\e[0m Membuat konfigurasi jaringan dan server Chromium..."
mkdir -p $HOME/chromium && cd $HOME/chromium

cat <<EOF > docker-compose.yaml
---
services:
  chromium:
    image: lscr.io/linuxserver/chromium:latest
    container_name: chromium
    security_opt:
      - seccomp:unconfined
    environment:
      - CUSTOM_USER=$CUSTOM_USER
      - PASSWORD=$PASSWORD
      - PUID=1000
      - PGID=1000
      - TZ=$TIMEZONE
      - LANG=en_US.UTF-8
      - CHROME_CLI=https://google.com/
    volumes:
      - /root/chromium/config:/config
    ports:
      - 3010:3000
      - 3011:3001
    shm_size: "1gb"
    restart: unless-stopped
EOF

if [ ! -f "docker-compose.yaml" ]; then
    echo -e "\e[31m[ERROR]\e[0m Gagal menulis file .yaml. Keluar..."
    exit 1
fi

echo -e "\e[34m[INFO]\e[0m Mengunduh dan menjalankan Chromium secara bersembunyi (Background)..."
echo -e "\e[33m[WAIT]\e[0m Silakan tunggu, ini membutuhkan waktu beberapa menit tergantung kecepatan internet VPS Anda..."

# Mengeksekusi secara silent agar teks log panjang "[+] Pulling 18/18..." tidak memenuhi layar terminal
docker-compose up -d >/dev/null 2>&1 || { echo -e "\e[31m[ERROR]\e[0m Gagal menjalankan kontainer. Keluar..."; exit 1; }

echo -e "\e[34m[INFO]\e[0m Membersihkan jejak file sementara Docker..."
docker system prune -f -a >/dev/null 2>&1

# Mengambil IP Publik Server
IPVPS=$(curl -s ifconfig.me)

# -------------------------------------------- #
# PANEL HASIL AKHIR (CLEAN OUTPUT DASHBOARD)
# -------------------------------------------- #
# Mengosongkan layar agar terlihat sangat rapi bagaikan aplikasi profesional
clear

echo -e "\e[36m"
cat << "EOF"
 _   _ _____ _____    _    ____ _____ ___  ____  _____ 
| \ | | ____|__  /   / \  / ___|_   _/ _ \|  _ \| ____|
|  \| |  _|   / /   / _ \ \___ \ | || | | | |_) |  _|  
| |\  | |___ / /_  / ___ \ ___) || || |_| |  _ <| |___ 
|_| \_|_____/____|/_/   \_\____/ |_| \___/|_| \_\_____|
                                                       
EOF
echo -e "\e[0m"

echo -e "\e[36m=================================================================\e[0m"
echo -e " \e[1;36m🎉 INSTALASI CHROMIUM VPS BERHASIL! 🎉\e[0m"
echo -e "\e[36m=================================================================\e[0m"
echo -e ""
echo -e " \e[1;32m🌐 ALAMAT AKSES BROWSER:\e[0m"
echo -e "    \e[34mHTTP  👉\e[0m \e[4;37mhttp://${IPVPS}:3010/\e[0m"
echo -e "    \e[34mHTTPS 👉\e[0m \e[4;37mhttps://${IPVPS}:3011/\e[0m  (Direkomendasikan)"
echo -e ""
echo -e " \e[1;33m🔐 KREDENSIAL LOGIN ANDA:\e[0m"
echo -e "    \e[33mUsername \e[0m : \e[1;32m${CUSTOM_USER}\e[0m"
echo -e "    \e[33mPassword \e[0m : \e[1;32m${PASSWORD}\e[0m"
echo -e ""
echo -e "\e[31m=================================================================\e[0m"
echo -e " \e[1;31m⚠️  PERHATIAN PENTING: SIMPAN USERNAME & PASSWORD DI ATAS! ⚠️\e[0m"
echo -e " Jika jendela ini ditutup, Anda tidak bisa melihatnya lagi."
echo -e "\e[31m=================================================================\e[0m"
echo -e ""
echo -e " \e[1;35m🌟 Didukung Oleh NEZASTORE 🌟\e[0m"
echo -e " 👉 \e[4;35mhttps://github.com/nezastore\e[0m 👈"
echo -e "\n"
