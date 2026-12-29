#!/usr/bin/env bash
set -Eeuo pipefail

# Базовая настройка Ubuntu/Debian-сервера.
# Запускать на сервере от root или через sudo:
#   sudo bash bootstrap-server.sh
#
# Не отключает вход по паролю автоматически: сначала добавьте SSH-ключ,
# проверьте вход в новой сессии и только затем при необходимости включите
# DISABLE_PASSWORD_AUTH=1.

USERNAME="${USERNAME:-and}"
DISABLE_PASSWORD_AUTH="${DISABLE_PASSWORD_AUTH:-0}"
SSH_PORT="${SSH_PORT:-22}"
FAIL2BAN_MAXRETRY="${FAIL2BAN_MAXRETRY:-5}"
FAIL2BAN_FINDTIME="${FAIL2BAN_FINDTIME:-10m}"
FAIL2BAN_BANTIME="${FAIL2BAN_BANTIME:-1h}"
WG_INTERFACE="${WG_INTERFACE:-wg0}"
WG_ADDRESS="${WG_ADDRESS:-10.8.0.1/24}"
WG_PORT="${WG_PORT:-51820}"
WG_SUBNET="${WG_SUBNET:-10.8.0.0/24}"
WG_EXTERNAL_INTERFACE="${WG_EXTERNAL_INTERFACE:-}"

log() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mОшибка: %s\033[0m\n' "$*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || die "запустите скрипт от root или через sudo"
command -v apt-get >/dev/null || die "скрипт рассчитан на Ubuntu/Debian (нет apt-get)"
[[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]] || die "некорректное имя пользователя: $USERNAME"
[[ "$SSH_PORT" =~ ^[0-9]+$ && "$SSH_PORT" -ge 1 && "$SSH_PORT" -le 65535 ]] || die "некорректный SSH_PORT"
[[ "$FAIL2BAN_MAXRETRY" =~ ^[0-9]+$ && "$FAIL2BAN_MAXRETRY" -ge 1 ]] || die "некорректный FAIL2BAN_MAXRETRY"
[[ "$WG_PORT" =~ ^[0-9]+$ && "$WG_PORT" -ge 1 && "$WG_PORT" -le 65535 ]] || die "некорректный WG_PORT"
[[ "$WG_INTERFACE" =~ ^[a-zA-Z0-9_.-]{1,15}$ ]] || die "некорректный WG_INTERFACE"

export DEBIAN_FRONTEND=noninteractive

log "Обновление пакетов"
apt-get update
apt-get -y upgrade

log "Установка базовых пакетов и Fail2ban"
apt-get install -y sudo openssh-server vim curl ca-certificates fail2ban wireguard iptables

log "Создание пользователя $USERNAME"
if id "$USERNAME" >/dev/null 2>&1; then
    usermod -s /bin/bash "$USERNAME"
else
    adduser --disabled-password --gecos "" "$USERNAME"
fi
usermod -aG sudo "$USERNAME"

# Создаём SSH-каталог с корректными правами. Ключ можно добавить отдельно:
# install -d -m 700 -o "$USERNAME" -g "$USERNAME" "/home/$USERNAME/.ssh"
# install -m 600 -o "$USERNAME" -g "$USERNAME" /path/to/key.pub "/home/$USERNAME/.ssh/authorized_keys"
install -d -m 700 -o "$USERNAME" -g "$USERNAME" "/home/$USERNAME/.ssh"
touch "/home/$USERNAME/.ssh/authorized_keys"
chown "$USERNAME:$USERNAME" "/home/$USERNAME/.ssh/authorized_keys"
chmod 600 "/home/$USERNAME/.ssh/authorized_keys"

log "Настройка SSH"
SSHD_CONFIG=/etc/ssh/sshd_config
BACKUP="${SSHD_CONFIG}.bak.$(date +%Y%m%d%H%M%S)"
cp -a "$SSHD_CONFIG" "$BACKUP"

set_sshd_option() {
    local key="$1" value="$2"
    if grep -Eq "^[[:space:]]*#?[[:space:]]*${key}[[:space:]]+" "$SSHD_CONFIG"; then
        sed -i -E "s|^[[:space:]]*#?[[:space:]]*${key}[[:space:]].*|${key} ${value}|" "$SSHD_CONFIG"
    else
        printf '\n%s %s\n' "$key" "$value" >> "$SSHD_CONFIG"
    fi
}

set_sshd_option "Port" "$SSH_PORT"
set_sshd_option "PubkeyAuthentication" "yes"
set_sshd_option "PermitRootLogin" "no"

if [[ "$DISABLE_PASSWORD_AUTH" == "1" ]]; then
    [[ -s "/home/$USERNAME/.ssh/authorized_keys" ]] || die "нельзя отключить пароль: authorized_keys пуст"
    set_sshd_option "PasswordAuthentication" "no"
    set_sshd_option "KbdInteractiveAuthentication" "no"
fi

sshd -t || { cp -a "$BACKUP" "$SSHD_CONFIG"; die "ошибка в sshd_config; восстановлена копия $BACKUP"; }
systemctl enable ssh 2>/dev/null || systemctl enable sshd
systemctl reload ssh 2>/dev/null || systemctl reload sshd

log "Настройка Fail2ban для SSH"
FAIL2BAN_LOCAL=/etc/fail2ban/jail.d/sshd.local
cat > "$FAIL2BAN_LOCAL" <<EOF
[sshd]
enabled = true
port = $SSH_PORT
backend = systemd
maxretry = $FAIL2BAN_MAXRETRY
findtime = $FAIL2BAN_FINDTIME
bantime = $FAIL2BAN_BANTIME
EOF
chmod 644 "$FAIL2BAN_LOCAL"
fail2ban-client -t
systemctl enable --now fail2ban
systemctl restart fail2ban



log "Настройка vim"
cat > /etc/vim/vimrc.local <<'VIMRC'
" === Отображение ===
set number              " номера строк
set relativenumber      " относительные номера (удобно для 5j, 12k)
set cursorline          " подсветка текущей строки
set showcmd             " показывать незавершённые команды
set showmatch           " подсвечивать парные скобки
set ruler               " позиция курсора внизу
set laststatus=2        " всегда показывать статус-бар
set wildmenu            " автодополнение команд по Tab
set scrolloff=8         " не давать курсору упираться в край
set signcolumn=yes      " колонка для значков (git, линтеры)

" === Отступы (для Python/Go/JS — 4 пробела) ===
set expandtab           " Tab → пробелы
set tabstop=4           " ширина Tab
set shiftwidth=4        " ширина автоотступа
set softtabstop=4
set autoindent          " сохранять отступ при новой строке
set smartindent

" === Поиск ===
set incsearch           " подсвечивать по мере ввода
set hlsearch            " подсвечивать все совпадения
set ignorecase          " игнорировать регистр...
set smartcase           " ...но не игнорировать, если есть заглавные

" === Поведение ===
set encoding=utf-8
set mouse=a             " мышь (удобно в SSH-терминале)
set clipboard=unnamedplus " системный буфер обмена (если vim с +clipboard)
set backspace=indent,eol,start
set hidden              " можно переключаться с несохранённого буфера
set noswapfile          " без .swp-файлов (на сервере удобнее)
set nobackup
set nowritebackup

" === История и время ===
set history=1000
set undofile            " persistent undo — отмена работает между сессиями
set undodir=~/.vim/undo//
set updatetime=300      " быстрее реакция на события

" === Производительность ===
set lazyredraw
set ttyfast
VIMRC

log "Готово"
printf 'Пользователь: %s\nSSH-порт: %s\nFail2ban: SSH, maxretry=%s, findtime=%s, bantime=%s\nWireGuard: %s, адрес=%s, UDP-порт=%s, внешний интерфейс=%s\nПубличный ключ WireGuard: %s\nРезервная копия SSH-конфига: %s\n' \
    "$USERNAME" "$SSH_PORT" "$FAIL2BAN_MAXRETRY" "$FAIL2BAN_FINDTIME" "$FAIL2BAN_BANTIME" \
    "$WG_INTERFACE" "$WG_ADDRESS" "$WG_PORT" "$WG_EXTERNAL_INTERFACE" "$WG_PUBLIC_KEY" "$BACKUP"
if [[ "$DISABLE_PASSWORD_AUTH" == "1" ]]; then
    printf 'Вход по паролю SSH отключён. Проверьте новую SSH-сессию до выхода из текущей.\n'
else
    printf 'Вход по паролю SSH пока НЕ отключён. Сначала добавьте ключ и проверьте вход.\n'
fi
