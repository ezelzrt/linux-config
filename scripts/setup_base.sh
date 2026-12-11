#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ── Colores ────────────────────────────────────────────────────────────────────
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_CYAN='\033[1;36m'
C_GREEN='\033[1;32m'
C_YELLOW='\033[1;33m'
C_RED='\033[1;31m'
C_BLUE='\033[1;34m'
C_DIM='\033[2m'

log_section() { echo -e "\n${C_CYAN}${C_BOLD}── $1 ──${C_RESET}"; }
log_ok()      { echo -e "  ${C_GREEN}✔${C_RESET}  $1"; }
log_skip()    { echo -e "  ${C_DIM}↷  $1 (ya instalado)${C_RESET}"; }
log_info()    { echo -e "  ${C_BLUE}→${C_RESET}  $1"; }
log_warn()    { echo -e "  ${C_YELLOW}⚠${C_RESET}  $1"; }
log_error()   { echo -e "  ${C_RED}✖${C_RESET}  $1"; }

declare -a PENDING_NOTES=()
SUDO_KEEPALIVE_PID=""

add_note() {
  local note="$1"
  local existing
  for existing in "${PENDING_NOTES[@]+"${PENDING_NOTES[@]}"}"; do
    [[ "$existing" == "$note" ]] && return
  done
  PENDING_NOTES+=("$note")
}

print_pending_notes() {
  if [[ ${#PENDING_NOTES[@]} -eq 0 ]]; then
    return
  fi
  echo -e "\n${C_YELLOW}${C_BOLD}── Próximos pasos manuales ──${C_RESET}"
  local note
  for note in "${PENDING_NOTES[@]}"; do
    echo -e "  ${C_YELLOW}•${C_RESET}  $note"
  done
}

start_sudo_keepalive() {
  [[ -n "$SUDO_KEEPALIVE_PID" ]] && return
  log_info "Solicitando permisos de administrador (se mantienen activos durante el setup)..."
  sudo -v
  (
    while true; do
      sudo -n true
      sleep 50
      kill -0 "$$" 2>/dev/null || exit
    done
  ) 2>/dev/null &
  SUDO_KEEPALIVE_PID=$!
}

cleanup() {
  if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then
    kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

ask_yes_no() {
  local prompt="$1"
  local default="${2:-Y}"
  local answer

  while true; do
    if [[ "$default" == "Y" ]]; then
      echo -en "  ${C_BOLD}?${C_RESET}  $prompt ${C_DIM}[Y/n]${C_RESET}: "
      read -r answer
      answer="${answer:-Y}"
    else
      echo -en "  ${C_BOLD}?${C_RESET}  $prompt ${C_DIM}[y/N]${C_RESET}: "
      read -r answer
      answer="${answer:-N}"
    fi

    case "$answer" in
      Y|y|yes|YES) return 0 ;;
      N|n|no|NO)   return 1 ;;
      *) log_warn "Respuesta inválida. Usá y/n." ;;
    esac
  done
}

install_apt_packages() {
  log_section "Paquetes base (apt)"
  local -a packages=(
    curl
    wget
    git
    ca-certificates
    gnupg
    lsb-release
    build-essential
    unzip
    zip
    jq
    htop
    tree
    gh
    fastfetch
    net-tools
    wireshark
    gnome-tweaks
    gnome-shell-extension-manager
    dconf-cli
    fonts-jetbrains-mono
  )

  log_info "Paquetes a instalar:"
  printf "    ${C_DIM}- %s${C_RESET}\n" "${packages[@]}"

  if ask_yes_no "¿Instalar paquetes base con apt?" "Y"; then
    sudo apt update -q
    sudo DEBIAN_FRONTEND=noninteractive apt install -y "${packages[@]}"
    log_ok "Paquetes base instalados."
    add_note "Autenticar GitHub CLI: gh auth login"
  fi
}

install_kitty() {
  log_section "Kitty"
  if ! ask_yes_no "¿Instalar Kitty (instalador oficial precompilado)?" "Y"; then
    return
  fi

  local kitty_app_dir="$HOME/.local/kitty.app"
  local kitty_bin="$kitty_app_dir/bin/kitty"
  local kitten_bin="$kitty_app_dir/bin/kitten"
  local desktop_src="$kitty_app_dir/share/applications/kitty.desktop"
  local desktop_dst="$HOME/.local/share/applications/kitty.desktop"
  local desktop_open_src="$kitty_app_dir/share/applications/kitty-open.desktop"
  local desktop_open_dst="$HOME/.local/share/applications/kitty-open.desktop"
  local xdg_terminals="$HOME/.config/xdg-terminals.list"
  local abs_home
  abs_home="$(readlink -f "$HOME")"

  if [[ -x "$kitty_bin" ]]; then
    log_skip "Kitty"
  else
    log_info "Instalando Kitty..."
    curl -L https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin
    log_ok "Kitty instalado."
  fi

  if [[ ! -x "$kitty_bin" || ! -x "$kitten_bin" ]]; then
    log_error "La instalación de Kitty no generó binarios esperados en $kitty_app_dir/bin."
    return 1
  fi

  mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.config"

  ln -sfn "$kitty_bin" "$HOME/.local/bin/kitty"
  ln -sfn "$kitten_bin" "$HOME/.local/bin/kitten"
  log_ok "Symlinks creados: ~/.local/bin/{kitty,kitten}"

  if [[ -f "$desktop_src" ]]; then
    cp "$desktop_src" "$desktop_dst"
    log_ok "kitty.desktop copiado a ~/.local/share/applications/"
  else
    log_warn "No se encontró kitty.desktop en ${C_DIM}$desktop_src${C_RESET}"
  fi

  if [[ -f "$desktop_open_src" ]]; then
    cp "$desktop_open_src" "$desktop_open_dst"
    log_ok "kitty-open.desktop copiado a ~/.local/share/applications/"
  else
    log_warn "No se encontró kitty-open.desktop en ${C_DIM}$desktop_open_src${C_RESET}"
  fi

  if compgen -G "$HOME/.local/share/applications/kitty*.desktop" >/dev/null 2>&1; then
    sed -i "s|Icon=kitty|Icon=$abs_home/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png|g" "$HOME/.local/share/applications/kitty"*.desktop
    sed -i "s|Exec=kitty|Exec=$abs_home/.local/kitty.app/bin/kitty|g" "$HOME/.local/share/applications/kitty"*.desktop
    log_ok "Actualizados Exec/Icon en kitty*.desktop"
  fi

  if [[ ! -f "$xdg_terminals" ]]; then
    printf 'kitty.desktop\n' > "$xdg_terminals"
    log_ok "Creado ~/.config/xdg-terminals.list con kitty.desktop"
  elif grep -qx 'kitty.desktop' "$xdg_terminals"; then
    log_skip "xdg-terminals.list"
  else
    printf 'kitty.desktop\n' > "$xdg_terminals"
    log_ok "Actualizado ~/.config/xdg-terminals.list con kitty.desktop"
  fi
}

install_yazi() {
  log_section "Yazi"
  if ! ask_yes_no "¿Instalar Yazi (último release binario)?" "Y"; then
    return
  fi

  log_info "Instalando dependencias de Yazi..."
  sudo apt update -q
  sudo apt install -y ffmpeg 7zip jq poppler-utils fd-find ripgrep fzf zoxide imagemagick
  log_ok "Dependencias instaladas."

  local api_url="https://api.github.com/repos/sxyazi/yazi/releases/latest"
  local asset_url
  asset_url="$(curl -fsSL "$api_url" | jq -r '[.assets[] | select(.name | test("x86_64-unknown-linux-gnu\\.zip$"))][0].browser_download_url')"

  if [[ -z "$asset_url" || "$asset_url" == "null" ]]; then
    log_error "No se encontró un asset x86_64-unknown-linux-gnu en el último release de Yazi."
    return 1
  fi

  local tmp_dir archive_path extract_dir
  tmp_dir="$(mktemp -d)"
  archive_path="$tmp_dir/yazi.zip"
  extract_dir=""

  log_info "Descargando release: ${C_DIM}$asset_url${C_RESET}"
  curl -fL "$asset_url" -o "$archive_path"

  log_info "Descomprimiendo release..."
  unzip -q "$archive_path" -d "$tmp_dir"

  for d in "$tmp_dir"/yazi-x86_64-unknown-linux-gnu*; do
    if [[ -d "$d" ]]; then
      extract_dir="$d"
      break
    fi
  done

  if [[ -z "$extract_dir" ]]; then
    rm -rf "$tmp_dir"
    log_error "No se encontró el directorio extraído de Yazi."
    return 1
  fi

  sudo mv -f "$extract_dir/yazi" /usr/local/bin/yazi
  sudo mv -f "$extract_dir/ya" /usr/local/bin/ya
  sudo chmod +x /usr/local/bin/yazi /usr/local/bin/ya

  rm -rf "$tmp_dir"
  log_ok "Yazi instalado en /usr/local/bin (yazi, ya)."
}

install_nerd_fonts_symbols() {
  log_section "Nerd Fonts Symbols"
  if ! ask_yes_no "¿Instalar fallback Symbols Nerd Font para Kitty?" "Y"; then
    return
  fi

  if fc-list | grep -qi "Symbols Nerd Font"; then
    log_skip "Symbols Nerd Font"
    return
  fi

  local tmp_dir archive_path fonts_dir
  tmp_dir="$(mktemp -d)"
  archive_path="$tmp_dir/NerdFontsSymbolsOnly.zip"
  fonts_dir="$HOME/.local/share/fonts"

  log_info "Descargando NerdFontsSymbolsOnly.zip..."
  curl -fL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.zip" -o "$archive_path"

  mkdir -p "$fonts_dir"
  log_info "Extrayendo SymbolsNerdFont-Regular.ttf..."
  unzip -j "$archive_path" '*SymbolsNerdFont-Regular.ttf' -d "$fonts_dir"

  log_info "Actualizando caché de fuentes..."
  fc-cache -fv >/dev/null

  rm -rf "$tmp_dir"
  log_ok "Symbols Nerd Font instalado en ~/.local/share/fonts"
}

install_rustup() {
  log_section "Rust (rustup)"
  if ! ask_yes_no "¿Instalar Rust (rustup oficial)?" "N"; then
    return
  fi

  if command -v rustup >/dev/null 2>&1; then
    log_skip "rustup"
    return
  fi

  log_info "Instalando Rust via rustup..."
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  # shellcheck disable=SC1090
  source "$HOME/.cargo/env"
  log_ok "Rust instalado: $(rustc --version)"
}

install_docker() {
  log_section "Docker"
  if ! ask_yes_no "¿Instalar Docker (repo oficial)?" "Y"; then
    return
  fi

  if command -v docker >/dev/null 2>&1; then
    log_skip "Docker ($(docker --version))"
    return
  fi

  log_info "Eliminando paquetes Docker conflictivos..."
  sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

  # Eliminar claves/repos previos conflictivos (formato viejo .gpg y .asc)
  sudo rm -f /etc/apt/keyrings/docker.gpg /etc/apt/keyrings/docker.asc
  sudo rm -f /etc/apt/sources.list.d/docker.list

  sudo install -m 0755 -d /etc/apt/keyrings

  log_info "Descargando clave GPG de Docker (.asc)..."
  # Usar formato moderno .asc (ASCII-armored) para evitar conflictos con docker.gpg
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

  sudo apt update -q
  sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  log_ok "Docker instalado."

  if ask_yes_no "¿Agregar usuario actual al grupo docker?" "Y"; then
    sudo groupadd docker 2>/dev/null || true
    sudo usermod -aG docker "$USER"
    log_warn "Cerrá y volvé a abrir sesión para activar el grupo docker."
    add_note "Cerrar y volver a abrir sesión para activar el grupo docker"
  fi
}

install_nvm_node() {
  log_section "NVM + Node.js LTS"
  if ! ask_yes_no "¿Instalar NVM y Node.js LTS?" "Y"; then
    return
  fi

  export NVM_DIR="$HOME/.nvm"
  if [[ ! -d "$NVM_DIR" ]]; then
    local nvm_tag
    nvm_tag="$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest 2>/dev/null | jq -r '.tag_name // empty' || true)"
    nvm_tag="${nvm_tag:-v0.40.3}"
    log_info "Instalando NVM ${nvm_tag}..."
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_tag}/install.sh" | bash
    log_ok "NVM instalado."
  else
    log_skip "NVM"
  fi

  # nvm.sh usa variables internas sin inicializar; desactivamos -u temporalmente
  set +u
  # shellcheck disable=SC1091
  [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

  if nvm ls --no-colors 2>/dev/null | grep -q "lts/\*\|$(nvm version-remote --lts 2>/dev/null)"; then
    log_skip "Node.js LTS ($(nvm version 'lts/*' 2>/dev/null))"
  else
    log_info "Instalando Node.js LTS..."
    nvm install --lts
    log_ok "Node.js LTS instalado."
  fi

  nvm alias default 'lts/*'
  nvm use --lts
  set -u
}

install_uv() {
  log_section "uv (Python package & project manager)"
  if ! ask_yes_no "¿Instalar uv / uvx?" "Y"; then
    return
  fi

  if command -v uv >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/uv" ]]; then
    log_skip "uv"
    return
  fi

  log_info "Instalando uv..."
  curl -LsSf https://astral.sh/uv/install.sh | sh
  log_ok "uv instalado."
}

install_go() {
  log_section "Go (Golang)"
  if ! ask_yes_no "¿Instalar Go (último release oficial en /usr/local/go)?" "N"; then
    return
  fi

  if command -v go >/dev/null 2>&1 || [[ -x "/usr/local/go/bin/go" ]]; then
    log_skip "Go ($("/usr/local/go/bin/go" version 2>/dev/null || go version))"
    return
  fi

  local go_ver
  go_ver="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -n 1)"
  if [[ -z "$go_ver" ]]; then
    log_error "No se pudo obtener la última versión de Go."
    return 1
  fi

  local tmp_tar="/tmp/${go_ver}.linux-amd64.tar.gz"
  log_info "Descargando ${go_ver}..."
  curl -fL "https://go.dev/dl/${go_ver}.linux-amd64.tar.gz" -o "$tmp_tar"
  sudo rm -rf /usr/local/go
  sudo tar -C /usr/local -xzf "$tmp_tar"
  rm -f "$tmp_tar"
  log_ok "Go instalado en /usr/local/go (${go_ver})."
}

install_google_chrome() {
  log_section "Google Chrome"
  if ! ask_yes_no "¿Instalar Google Chrome?" "Y"; then
    return
  fi

  if command -v google-chrome >/dev/null 2>&1; then
    log_skip "Google Chrome"
    return
  fi

  log_info "Instalando Google Chrome..."
  wget -q -O - https://dl.google.com/linux/linux_signing_key.pub \
    | sudo gpg --dearmor -o /usr/share/keyrings/google-chrome-keyring.gpg
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome-keyring.gpg] https://dl.google.com/linux/chrome/deb/ stable main" \
    | sudo tee /etc/apt/sources.list.d/google-chrome.list > /dev/null
  sudo apt update -q
  sudo apt install -y google-chrome-stable
  log_ok "Google Chrome instalado."
}

install_bruno() {
  log_section "Bruno API Client"
  if ! ask_yes_no "¿Instalar Bruno API Client?" "Y"; then
    return
  fi

  if command -v bruno >/dev/null 2>&1; then
    log_skip "Bruno"
    return
  fi

  log_info "Instalando Bruno..."
  sudo mkdir -p /etc/apt/keyrings
  # Pre-crear carpeta gnupg de root para evitar error de archivo temporal con sudo gpg
  sudo mkdir -p /root/.gnupg
  sudo chmod 700 /root/.gnupg
  sudo gpg --no-default-keyring \
           --keyring /etc/apt/keyrings/bruno.gpg \
           --keyserver keyserver.ubuntu.com \
           --recv-keys 9FA6017ECABE0266
  echo "deb [signed-by=/etc/apt/keyrings/bruno.gpg] http://debian.usebruno.com/ bruno stable" \
    | sudo tee /etc/apt/sources.list.d/bruno.list > /dev/null
  sudo apt update -q
  sudo apt install -y bruno
  log_ok "Bruno instalado."
}

install_vscode() {
  log_section "Visual Studio Code"
  if ! ask_yes_no "¿Instalar Visual Studio Code?" "Y"; then
    return
  fi

  if command -v code >/dev/null 2>&1; then
    log_skip "VS Code"
    return
  fi

  log_info "Instalando VS Code..."
  wget -qO- https://packages.microsoft.com/keys/microsoft.asc \
    | gpg --dearmor > /tmp/packages.microsoft.gpg
  sudo install -D -o root -g root -m 644 /tmp/packages.microsoft.gpg \
    /usr/share/keyrings/packages.microsoft.gpg
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
    | sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null
  rm /tmp/packages.microsoft.gpg
  sudo apt update -q
  sudo apt install -y code
  log_ok "VS Code instalado."
  log_warn "Iniciá sesión en VS Code para sincronizar extensiones y configuración."
  add_note "Iniciar sesión en VS Code para sincronizar extensiones y configuración"
}

install_slack() {
  log_section "Slack"
  if ! ask_yes_no "¿Instalar Slack (vía Snap)?" "N"; then
    return
  fi

  if command -v slack >/dev/null 2>&1 || snap list slack >/dev/null 2>&1; then
    log_skip "Slack"
    return
  fi

  if ! command -v snap >/dev/null 2>&1; then
    sudo apt update -q
    sudo apt install -y snapd
  fi

  log_info "Instalando Slack..."
  sudo snap install slack
  log_ok "Slack instalado."
}

install_zoom() {
  log_section "Zoom"
  if ! ask_yes_no "¿Instalar Zoom?" "Y"; then
    return
  fi

  if command -v zoom >/dev/null 2>&1; then
    log_skip "Zoom"
    return
  fi

  log_info "Descargando Zoom..."
  wget -q -O /tmp/zoom_amd64.deb https://zoom.us/client/latest/zoom_amd64.deb
  sudo apt install -y /tmp/zoom_amd64.deb
  rm /tmp/zoom_amd64.deb
  log_ok "Zoom instalado."
}

install_snap_apps() {
  log_section "Apps Snap (Discord, Postman, Spotify)"
  if ! ask_yes_no "¿Configurar aplicaciones por Snap (Discord, Postman, Spotify)?" "Y"; then
    return
  fi

  if ! command -v snap >/dev/null 2>&1; then
    log_info "snapd no encontrado. Instalando..."
    sudo apt update -q
    sudo apt install -y snapd
    log_ok "snapd instalado."
  fi

  if ask_yes_no "¿Instalar Discord?" "Y"; then
    if ! snap list discord >/dev/null 2>&1; then
      log_info "Instalando Discord..."
      sudo snap install discord
      log_ok "Discord instalado."
    else
      log_skip "Discord"
    fi
  fi

  if ask_yes_no "¿Instalar Postman?" "N"; then
    if ! snap list postman >/dev/null 2>&1; then
      log_info "Instalando Postman..."
      sudo snap install postman --classic
      log_ok "Postman instalado."
    else
      log_skip "Postman"
    fi
  fi

  if ask_yes_no "¿Instalar Spotify?" "Y"; then
    if ! snap list spotify >/dev/null 2>&1; then
      log_info "Instalando Spotify..."
      sudo snap install spotify
      log_ok "Spotify instalado."
    else
      log_skip "Spotify"
    fi
  fi
}

install_claude_cli() {
  log_section "Claude Code CLI"
  if ! ask_yes_no "¿Instalar Claude Code CLI?" "Y"; then
    return
  fi

  if command -v claude >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/claude" ]]; then
    log_skip "Claude Code CLI"
    return
  fi

  log_info "Instalando Claude Code CLI..."
  curl -fsSL https://claude.ai/install.sh | bash
  log_ok "Claude Code CLI instalado."
}

install_claude_desktop() {
  log_section "Claude Desktop"
  if ! ask_yes_no "¿Instalar Claude Desktop (repo APT oficial)?" "Y"; then
    return
  fi

  if dpkg -s claude-desktop >/dev/null 2>&1; then
    log_skip "Claude Desktop"
    return
  fi

  log_info "Configurando repo oficial de Claude Desktop..."
  sudo install -m 0755 -d /usr/share/keyrings
  sudo curl -fsSLo /usr/share/keyrings/claude-desktop-archive-keyring.asc \
    https://downloads.claude.ai/claude-desktop/key.asc
  sudo tee /etc/apt/sources.list.d/claude-desktop.sources > /dev/null <<'EOF'
Types: deb
URIs: https://downloads.claude.ai/claude-desktop/apt/stable
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/claude-desktop-archive-keyring.asc
EOF
  sudo apt update -q
  sudo apt install -y claude-desktop
  log_ok "Claude Desktop instalado."
}

install_opencode() {
  log_section "OpenCode (CLI + Desktop App)"

  if ask_yes_no "¿Instalar OpenCode CLI?" "Y"; then
    if command -v opencode >/dev/null 2>&1 || [[ -x "$HOME/.opencode/bin/opencode" ]]; then
      log_skip "OpenCode CLI"
    else
      log_info "Instalando OpenCode CLI..."
      curl -fsSL https://opencode.ai/install | bash
      log_ok "OpenCode CLI instalado."
    fi
  fi

  if ask_yes_no "¿Instalar OpenCode Desktop App (.deb oficial)?" "Y"; then
    if dpkg -s opencode-desktop >/dev/null 2>&1 || [[ -x "$HOME/.local/opt/opencode-desktop/AppRun" ]]; then
      log_skip "OpenCode Desktop"
    else
      local asset_url
      asset_url="$(curl -fsSL https://api.github.com/repos/anomalyco/opencode/releases/latest \
        | jq -r '[.assets[] | select(.name | test("opencode-desktop-linux-amd64\\.deb$"))][0].browser_download_url')"
      if [[ -z "$asset_url" || "$asset_url" == "null" ]]; then
        log_warn "No se encontró el .deb de OpenCode Desktop en el último release."
        log_info "Descargalo manualmente desde: https://opencode.ai/download"
      else
        local tmp_deb="/tmp/opencode-desktop-amd64.deb"
        log_info "Descargando OpenCode Desktop..."
        curl -fL "$asset_url" -o "$tmp_deb"
        sudo apt install -y "$tmp_deb"
        rm -f "$tmp_deb"
        log_ok "OpenCode Desktop instalado."
      fi
    fi
  fi
}

install_antigravity() {
  log_section "Antigravity"
  if ! ask_yes_no "¿Instalar Antigravity?" "Y"; then
    return
  fi

  if command -v antigravity >/dev/null 2>&1 || [[ -x "$HOME/.local/opt/Antigravity/antigravity" ]]; then
    log_skip "Antigravity"
    return
  fi

  log_info "Antigravity se distribuye desde su sitio oficial (tarball / instalador)."
  log_info "Descargalo desde: https://antigravity.google/download"
  log_info "Extraelo en ~/.local/opt/Antigravity y creá ~/.local/share/applications/antigravity.desktop"
  add_note "Descargar e instalar Antigravity desde https://antigravity.google/download"
}

install_flatpak_apps() {
  log_section "Flatpak (Heroic Games Launcher)"
  if ! ask_yes_no "¿Configurar Flatpak + Flathub (Heroic Games Launcher)?" "N"; then
    return
  fi

  if ! command -v flatpak >/dev/null 2>&1; then
    log_info "Instalando flatpak..."
    sudo apt update -q
    sudo apt install -y flatpak
    log_ok "flatpak instalado."
  fi

  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

  if ask_yes_no "¿Instalar Heroic Games Launcher?" "Y"; then
    if flatpak info com.heroicgameslauncher.hgl >/dev/null 2>&1; then
      log_skip "Heroic Games Launcher"
    else
      flatpak install -y flathub com.heroicgameslauncher.hgl
      log_ok "Heroic Games Launcher instalado."
    fi
  fi
}

install_steam() {
  log_section "Steam"
  if ! ask_yes_no "¿Instalar Steam?" "N"; then
    return
  fi

  if command -v steam >/dev/null 2>&1 || dpkg -s steam-installer >/dev/null 2>&1; then
    log_skip "Steam"
    return
  fi

  log_info "Habilitando arquitectura i386 e instalando Steam..."
  sudo dpkg --add-architecture i386
  sudo apt update -q
  sudo apt install -y steam-installer
  log_ok "Steam instalado."
}

install_mesen() {
  log_section "Mesen (Emulador NES/SNES/GB/GBA/PCE/SMS)"
  if ! ask_yes_no "¿Instalar Mesen (último release binario de Mesen2)?" "N"; then
    return
  fi

  local opt_dir="$HOME/.local/opt/Mesen"
  if [[ -x "$opt_dir/Mesen" ]]; then
    log_skip "Mesen"
    return
  fi

  local asset_url
  asset_url="$(curl -fsSL https://api.github.com/repos/SourMesen/Mesen2/releases/latest \
    | jq -r '[.assets[] | select(.name | test("Linux_x64\\.zip$"))][0].browser_download_url')"

  if [[ -z "$asset_url" || "$asset_url" == "null" ]]; then
    log_error "No se encontró el asset Linux_x64.zip en el último release de Mesen2."
    return 1
  fi

  local tmp_dir
  tmp_dir="$(mktemp -d)"
  log_info "Descargando Mesen..."
  curl -fL "$asset_url" -o "$tmp_dir/mesen.zip"
  mkdir -p "$opt_dir" "$HOME/.local/bin" "$HOME/.local/share/applications"
  unzip -qo "$tmp_dir/mesen.zip" -d "$opt_dir"
  chmod +x "$opt_dir/Mesen"
  ln -sfn "$opt_dir/Mesen" "$HOME/.local/bin/mesen"

  cat > "$HOME/.local/share/applications/mesen.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Mesen
Comment=Emulador NES/SNES/GB/GBA/PCE/SMS
Exec=$opt_dir/Mesen %f
Terminal=false
Categories=Game;Emulator;
EOF

  rm -rf "$tmp_dir"
  log_ok "Mesen instalado en ~/.local/opt/Mesen (symlink ~/.local/bin/mesen)."
}

install_netbird() {
  log_section "NetBird (VPN)"
  if ! ask_yes_no "¿Instalar NetBird + NetBird UI?" "N"; then
    return
  fi

  if command -v netbird >/dev/null 2>&1; then
    log_skip "NetBird"
    return
  fi

  log_info "Instalando NetBird..."
  sudo install -m 0755 -d /usr/share/keyrings
  curl -fsSL https://pkgs.netbird.io/debian/public.key \
    | sudo gpg --dearmor -o /usr/share/keyrings/netbird-archive-keyring.gpg
  sudo tee /etc/apt/sources.list.d/netbird.sources > /dev/null <<'EOF'
Types: deb
URIs: https://pkgs.netbird.io/debian
Suites: stable
Components: main
Signed-By: /usr/share/keyrings/netbird-archive-keyring.gpg
EOF
  sudo apt update -q
  sudo apt install -y netbird netbird-ui
  log_ok "NetBird instalado."
}

setup_git_profile() {
  log_section "Perfil Git"
  local source_gitconfig="$ROOT_DIR/dotfiles/git/.gitconfig"
  local target_gitconfig="$HOME/.gitconfig"

  if [[ ! -f "$source_gitconfig" ]]; then
    log_warn "No existe $source_gitconfig. Saltando perfil git."
    return
  fi

  if ask_yes_no "¿Aplicar perfil git desde dotfiles/git/.gitconfig?" "Y"; then
    if [[ -f "$target_gitconfig" && ! -L "$target_gitconfig" ]]; then
      cp "$target_gitconfig" "$target_gitconfig.bak.$(date +%Y%m%d%H%M%S)"
      log_info "Backup creado de ~/.gitconfig"
    fi
    ln -sfn "$source_gitconfig" "$target_gitconfig"
    log_ok "Perfil git aplicado desde el repo."
  fi
}

setup_dualboot_time_sync() {
  log_section "Dual Boot — sincronización de hora"
  if ! ask_yes_no "¿Configurar sincronización de hora para dual boot Windows/Linux?" "N"; then
    return
  fi

  sudo timedatectl set-local-rtc 1 --adjust-system-clock
  log_ok "RTC configurado en hora local para dual boot."
}

setup_corectrl() {
  log_section "CoreCtrl (GPU AMD)"
  if ! ask_yes_no "¿Instalar y configurar CoreCtrl? (para GPU's AMD)" "N"; then
    return
  fi

  if command -v corectrl >/dev/null 2>&1; then
    log_skip "CoreCtrl"
  else
    sudo apt update -q
    sudo apt install -y corectrl
    log_ok "CoreCtrl instalado."
  fi

  mkdir -p "$HOME/.config/autostart"
  if [[ -f "/usr/share/applications/org.corectrl.corectrl.desktop" ]]; then
    cp /usr/share/applications/org.corectrl.corectrl.desktop \
       "$HOME/.config/autostart/org.corectrl.CoreCtrl.desktop"
    log_ok "Autostart configurado."
  fi

  local user_group
  user_group="$(id -gn)"
  sudo tee /etc/polkit-1/rules.d/90-corectrl.rules > /dev/null <<EOF
polkit.addRule(function(action, subject) {
    if ((action.id == "org.corectrl.helper.init" ||
         action.id == "org.corectrl.helperkiller.init") &&
        subject.local == true &&
        subject.active == true &&
        subject.isInGroup("$user_group")) {
            return polkit.Result.YES;
    }
});
EOF
  log_ok "Regla polkit creada."

  if [[ -f "$ROOT_DIR/configs/profile_coreCtrl_RX580.ccpro" ]]; then
    log_warn "Perfil detectado: $ROOT_DIR/configs/profile_coreCtrl_RX580.ccpro"
    log_warn "Importalo manualmente: CoreCtrl → Profiles → Import profile"
    add_note "Importar perfil CoreCtrl: CoreCtrl → Profiles → Import profile ($ROOT_DIR/configs/profile_coreCtrl_RX580.ccpro)"
  else
    log_warn "No se encontró profile_coreCtrl_RX580.ccpro en $ROOT_DIR/configs"
  fi
}

run_core_dev() {
  install_apt_packages
  install_kitty
  install_yazi
  install_nerd_fonts_symbols
  install_rustup
  install_docker
  install_nvm_node
  install_uv
  install_go
  setup_git_profile
}

run_desktop_apps() {
  install_google_chrome
  install_bruno
  install_vscode
  install_slack
  install_zoom
  install_snap_apps
}

run_ai_tools() {
  install_claude_cli
  install_claude_desktop
  install_opencode
  install_antigravity
}

run_gaming_extras() {
  install_flatpak_apps
  install_steam
  install_mesen
  install_netbird
  setup_dualboot_time_sync
  setup_corectrl
}

show_base_menu() {
  cat <<'EOF'

────────────────── Setup Base ──────────────────
1) Core & Dev (apt, Kitty, Yazi, Docker, NVM, uv, Go, Git)
2) Apps Desktop (Chrome, Bruno, VS Code, Slack, Zoom, Snaps)
3) Herramientas IA (Claude CLI/Desktop, OpenCode, Antigravity)
4) Gaming & Extras (Heroic, Steam, Mesen, NetBird, Dual-boot, CoreCtrl)
5) Todo paso a paso
0) Volver / Salir
────────────────────────────────────────────────
EOF
}

main() {
  echo -e "\n${C_CYAN}${C_BOLD}════════════════════════════════════${C_RESET}"
  echo -e "${C_CYAN}${C_BOLD}   Setup Base${C_RESET}"
  echo -e "${C_CYAN}${C_BOLD}════════════════════════════════════${C_RESET}"

  local ran_any=0
  while true; do
    show_base_menu
    read -r -p "Elegí una categoría: " selected
    case "$selected" in
      1)
        start_sudo_keepalive
        run_core_dev
        ran_any=1
        ;;
      2)
        start_sudo_keepalive
        run_desktop_apps
        ran_any=1
        ;;
      3)
        start_sudo_keepalive
        run_ai_tools
        ran_any=1
        ;;
      4)
        start_sudo_keepalive
        run_gaming_extras
        ran_any=1
        ;;
      5)
        start_sudo_keepalive
        run_core_dev
        run_desktop_apps
        run_ai_tools
        run_gaming_extras
        ran_any=1
        break
        ;;
      0)
        break
        ;;
      *)
        log_warn "Opción inválida."
        ;;
    esac
  done

  if (( ran_any )); then
    print_pending_notes
    echo -e "\n${C_GREEN}${C_BOLD}✔ Setup base finalizado.${C_RESET}\n"
  fi
}

main "$@"
