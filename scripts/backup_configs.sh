#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
USER_PLACEHOLDER="NOMBRE_USUARIO_PLACEHOLDER"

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
log_skip()    { echo -e "  ${C_DIM}↷  $1${C_RESET}"; }
log_info()    { echo -e "  ${C_BLUE}→${C_RESET}  $1"; }
log_warn()    { echo -e "  ${C_YELLOW}⚠${C_RESET}  $1"; }
log_error()   { echo -e "  ${C_RED}✖${C_RESET}  $1"; }

sanitize_username_placeholders_in_file() {
  local file="$1"
  [[ -f "$file" ]] || return

  if grep -Iq . "$file"; then
    BACKUP_USER="$USER" USER_PLACEHOLDER="$USER_PLACEHOLDER" perl -i -pe \
      's/(?<![A-Za-z0-9_])\Q$ENV{BACKUP_USER}\E(?![A-Za-z0-9_])/$ENV{USER_PLACEHOLDER}/g' "$file"
  fi
}

sanitize_username_placeholders_in_dir() {
  local dir="$1"
  [[ -d "$dir" ]] || return

  while IFS= read -r -d '' file; do
    sanitize_username_placeholders_in_file "$file"
  done < <(find "$dir" -type f -print0)
}

remove_dconf_sections() {
  local file="$1"
  local section_regex="$2"
  local tmp
  tmp="$(mktemp)"

  awk -v section_regex="$section_regex" '
    /^\[[^]]+\]$/ {
      section=$0
      gsub(/^\[/, "", section)
      gsub(/\]$/, "", section)
      skip=(section ~ section_regex)
    }
    !skip { print }
  ' "$file" > "$tmp"

  mv "$tmp" "$file"
}

sanitize_dconf_privacy() {
  local file="$1"
  local mode="${2:-settings}"
  [[ -f "$file" ]] || return

  if [[ "$mode" == "extensions" ]]; then
    remove_dconf_sections "$file" '^gsconnect($|/)'
    return
  fi

  # En gnome-settings.dconf quitamos:
  # - shell/extensions (ya viven separados en gnome-extensions.dconf, evita duplicación)
  # - portal/filechooser (rutas locales recientes)
  # - nm-applet/eap (UUIDs de redes Wi-Fi empresariales)
  # - deja-dup (metadata de backups)
  # - desktop/notifications/application (historial de apps/PWAs)
  # - gsconnect / kdeconnect (dispositivos emparejados)
  remove_dconf_sections "$file" '^shell/extensions($|/)|^portal/filechooser($|/)|^nm-applet/eap($|/)|^deja-dup($|/)|^desktop/notifications/application($|/)'

  sed -i \
    -e "s/, 'gsconnect@andyholmes.github.io'//g" \
    -e "s/'gsconnect@andyholmes.github.io', //g" \
    -e "s/'gsconnect@andyholmes.github.io'//g" \
    -e "s/, 'org-kde-kdeconnect-daemon'//g" \
    -e "s/'org-kde-kdeconnect-daemon', //g" \
    -e "s/'org-kde-kdeconnect-daemon'//g" \
    -e "s/, 'org-gnome-shell-extensions-gsconnect'//g" \
    -e "s/'org-gnome-shell-extensions-gsconnect', //g" \
    -e "s/'org-gnome-shell-extensions-gsconnect'//g" \
    "$file"
}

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

copy_if_exists() {
  local source="$1"
  local target="$2"
  local sanitize="${3:-true}"
  if [[ ! -f "$source" ]]; then
    log_skip "No encontrado: ${C_DIM}$source${C_RESET}"
    return
  fi

  local tmp
  tmp="$(mktemp)"
  cp "$source" "$tmp"
  if [[ "$sanitize" == "true" ]]; then
    sanitize_username_placeholders_in_file "$tmp"
  fi

  if [[ ! -f "$target" ]]; then
    mv "$tmp" "$target"
    log_ok "Guardado: ${C_DIM}$(basename "$target")${C_RESET}"
  elif diff -q "$tmp" "$target" >/dev/null 2>&1; then
    rm -f "$tmp"
    log_skip "$(basename "$source") sin cambios"
  else
    mv "$tmp" "$target"
    log_ok "Actualizado: ${C_DIM}$(basename "$target")${C_RESET}"
  fi
}

copy_dir_if_exists() {
  local source="$1"
  local target="$2"
  local sanitize="${3:-true}"

  if [[ ! -d "$source" ]]; then
    log_skip "${C_DIM}$source${C_RESET}"
    return
  fi

  mkdir -p "$(dirname "$target")"

  local tmp_dir
  tmp_dir="$(mktemp -d)"
  cp -a "$source/." "$tmp_dir/"
  find "$tmp_dir" -type f \( -name '*.bak' -o -name '*.bak.*' -o -name '*.tmp' \) -delete
  if [[ "$sanitize" == "true" ]]; then
    sanitize_username_placeholders_in_dir "$tmp_dir"
  fi

  if [[ ! -d "$target" ]]; then
    mkdir -p "$target"
    cp -a "$tmp_dir/." "$target/"
    rm -rf "$tmp_dir"
    log_ok "Guardado dir: ${C_DIM}$(basename "$target")${C_RESET}"
  elif diff -qr "$tmp_dir" "$target" >/dev/null 2>&1; then
    rm -rf "$tmp_dir"
    log_skip "$(basename "$source") sin cambios"
  else
    rm -rf "$target"
    mkdir -p "$target"
    cp -a "$tmp_dir/." "$target/"
    rm -rf "$tmp_dir"
    log_ok "Actualizado dir: ${C_DIM}$(basename "$target")${C_RESET}"
  fi
}

# ── Selección / creación de perfil ────────────────────────────────────────────
# Imprime el nombre del perfil elegido en stdout (las demás salidas van a stderr).
# Retorna 0 siempre; el llamador captura stdout.
select_or_create_profile() {
  local profiles_dir="$ROOT_DIR/profiles"
  mkdir -p "$profiles_dir"

  # Listar perfiles existentes
  local -a existing=()
  while IFS= read -r -d '' d; do
    existing+=("$(basename "$d")")
  done < <(find "$profiles_dir" -mindepth 1 -maxdepth 1 -type d -print0 | sort -z)

  echo -e "\n${C_CYAN}${C_BOLD}── Perfil de backup ──${C_RESET}" >&2

  # ── Helper: pedir un nombre nuevo válido y que no exista ──────────────────
  ask_new_profile_name() {
    local name=""
    while true; do
      echo -en "  ${C_BOLD}?${C_RESET}  Nombre del nuevo perfil: " >&2
      read -r name
      # Sanitizar: solo alfanuméricos, guiones y guiones bajos
      name="${name//[^a-zA-Z0-9_-]/-}"
      name="${name#-}"   # quitar guión inicial
      name="${name%-}"   # quitar guión final
      if [[ -z "$name" ]]; then
        log_warn "El nombre no puede estar vacío. Intentá de nuevo." >&2
        continue
      fi
      # Verificar que no exista ya
      local exists=0
      for e in "${existing[@]}"; do
        if [[ "$e" == "$name" ]]; then
          exists=1
          break
        fi
      done
      if (( exists )); then
        log_warn "Ya existe un perfil llamado '${C_BOLD}$name${C_RESET}'. Elegí otro nombre." >&2
        continue
      fi
      echo "$name"
      return
    done
  }

  local chosen_name=""

  if [[ ${#existing[@]} -eq 0 ]]; then
    # Sin perfiles: pedir nombre directamente
    echo -e "  ${C_BLUE}→${C_RESET}  No hay perfiles existentes." >&2
    chosen_name="$(ask_new_profile_name)"
    echo -e "  ${C_BLUE}→${C_RESET}  Creando perfil: ${C_BOLD}$chosen_name${C_RESET}" >&2
  else
    # Con perfiles: mostrar menú
    echo -e "  Perfiles disponibles:" >&2
    local i=1
    for name in "${existing[@]}"; do
      echo -e "    ${C_BOLD}$i)${C_RESET}  $name" >&2
      (( i++ ))
    done
    echo -e "    ${C_BOLD}n)${C_RESET}  Crear perfil nuevo" >&2

    while true; do
      echo -en "  ${C_BOLD}?${C_RESET}  Elegí un número para sobreescribir o ${C_BOLD}n${C_RESET} para nuevo: " >&2
      read -r answer

      if [[ "$answer" =~ ^[0-9]+$ ]]; then
        local idx=$(( answer - 1 ))
        if (( idx >= 0 && idx < ${#existing[@]} )); then
          chosen_name="${existing[$idx]}"
          echo -e "  ${C_BLUE}→${C_RESET}  Sobreescribiendo perfil: ${C_BOLD}$chosen_name${C_RESET}" >&2
          break
        else
          log_warn "Número fuera de rango." >&2
        fi
      elif [[ "$answer" == "n" ]]; then
        chosen_name="$(ask_new_profile_name)"
        echo -e "  ${C_BLUE}→${C_RESET}  Creando perfil: ${C_BOLD}$chosen_name${C_RESET}" >&2
        break
      else
        log_warn "Opción inválida. Ingresá un número o 'n'." >&2
      fi
    done
  fi

  echo "$chosen_name"
}

backup_dotfiles() {
  local profile_name="$1"
  local dotfiles_dir="$ROOT_DIR/profiles/$profile_name/dotfiles"
  local dotconfig_dir="$dotfiles_dir/.config"

  log_section "Backup [TERMINAL] dotfiles → perfil '$profile_name'"
  mkdir -p "$dotfiles_dir" "$dotconfig_dir"

  copy_if_exists "$HOME/.zshrc"    "$dotfiles_dir/.zshrc"
  copy_if_exists "$HOME/.bashrc"   "$dotfiles_dir/.bashrc"
  copy_if_exists "$HOME/.profile"  "$dotfiles_dir/.profile"
  copy_if_exists "$HOME/.config/starship.toml" "$dotconfig_dir/starship.toml"
  copy_if_exists "$HOME/.config/starship_gnome.toml" "$dotconfig_dir/starship_gnome.toml"
  copy_dir_if_exists "$HOME/.config/kitty" "$dotconfig_dir/kitty"
  copy_dir_if_exists "$HOME/.config/fastfetch" "$dotconfig_dir/fastfetch"
  copy_if_exists "$HOME/.config/xdg-terminals.list" "$dotconfig_dir/xdg-terminals.list"
  copy_dir_if_exists "$HOME/.zsh_funcs" "$dotfiles_dir/.zsh_funcs"
}

detect_monitor_id() {
  local mon=""
  if command -v gnome-randr >/dev/null 2>&1; then
    mon="$(gnome-randr 2>/dev/null | awk '/^[A-Za-z0-9-]+ connected/{print $1; exit}' || true)"
  fi
  if [[ -z "$mon" ]] && command -v xrandr >/dev/null 2>&1; then
    mon="$(xrandr --query 2>/dev/null | awk '/ connected( primary)?/ && $1 !~ /^XWAYLAND/{print $1; exit}' || true)"
  fi
  echo "$mon"
}

backup_dconf() {
  local profile_name="$1"
  local profile_dir="$ROOT_DIR/profiles/$profile_name"
  local dconf_dir="$profile_dir/dconf"
  local img_dir="$profile_dir/img"

  log_section "Backup dconf → perfil '$profile_name'"
  mkdir -p "$dconf_dir" "$img_dir"

  # ── Detectar monitor principal ─────────────────────────────────────────────
  local monitor_id=""
  monitor_id="$(detect_monitor_id || true)"

  local -a sed_args=(-e "s|$HOME|HOME_PLACEHOLDER|g")
  if [[ -n "$monitor_id" ]]; then
    log_info "Monitor detectado para sanitizar: ${C_BOLD}$monitor_id${C_RESET}"
    # Primero el patrón más específico (connector), luego el genérico
    sed_args+=(-e "s|preferred-monitor-by-connector='$monitor_id'|preferred-monitor-by-connector='CONNECTOR_PLACEHOLDER'|g")
    sed_args+=(-e "s|$monitor_id|MONITOR_PLACEHOLDER|g")
  else
    log_warn "No se pudo detectar el monitor. El backup puede contener IDs específicos de hardware."
  fi

  # ── Volcar dconf ───────────────────────────────────────────────────────────
  dconf dump /org/gnome/ \
    | sed "${sed_args[@]}" \
    > "$dconf_dir/gnome-settings.dconf"

  sanitize_username_placeholders_in_file "$dconf_dir/gnome-settings.dconf"
  sanitize_dconf_privacy "$dconf_dir/gnome-settings.dconf" "settings"

  log_ok "Guardado: profiles/$profile_name/dconf/gnome-settings.dconf"

  dconf dump /org/gnome/shell/extensions/ \
    | sed "${sed_args[@]}" \
    > "$dconf_dir/gnome-extensions.dconf"

  sanitize_username_placeholders_in_file "$dconf_dir/gnome-extensions.dconf"
  sanitize_dconf_privacy "$dconf_dir/gnome-extensions.dconf" "extensions"

  log_ok "Guardado: profiles/$profile_name/dconf/gnome-extensions.dconf"

  # ── Copiar wallpapers referenciados en el dconf ────────────────────────────
  # Buscamos líneas con 'HOME_PLACEHOLDER/...' que apunten a archivos de imagen
  log_info "Buscando wallpapers referenciados en el dconf..."
  local copied_count=0
  while IFS= read -r placeholder_path; do
    # Reconstruir el path real en el sistema actual
    local real_path="${placeholder_path/HOME_PLACEHOLDER/$HOME}"
    if [[ -f "$real_path" ]]; then
      local filename
      filename="$(basename "$real_path")"
      cp "$real_path" "$img_dir/$filename"
      log_ok "Wallpaper copiado: ${C_DIM}$filename${C_RESET}"
      (( copied_count++ )) || true
    fi
  done < <(
    grep -ohE "HOME_PLACEHOLDER[^'\" )>]+" "$dconf_dir/gnome-settings.dconf" \
      "$dconf_dir/gnome-extensions.dconf" 2>/dev/null \
    | grep -iE "\.(jpg|jpeg|png|webp|gif|svg|bmp)$" \
    | sort -u
  )

  if (( copied_count == 0 )); then
    log_info "No se encontraron wallpapers referenciados (o ya están en el perfil)."
  fi
}

backup_gitconfig() {
  log_section "Backup .gitconfig"
  local src="$HOME/.gitconfig"
  local dst="$ROOT_DIR/dotfiles/git/.gitconfig"

  if [[ ! -f "$src" ]]; then
    log_skip "No encontrado: ${C_DIM}$src${C_RESET}"
    return
  fi

  mkdir -p "$(dirname "$dst")"
  local tmp
  tmp="$(mktemp)"
  # Reemplazar $HOME/ por ~/ para portabilidad sin filtrar usuario y omitir excludesfile local
  sed -e "s|$HOME/|~/|g" "$src" > "$tmp"

  if [[ ! -f "$dst" ]]; then
    mv "$tmp" "$dst"
    log_ok "Guardado: ${C_DIM}.gitconfig${C_RESET}"
  elif diff -q "$tmp" "$dst" >/dev/null 2>&1; then
    rm -f "$tmp"
    log_skip ".gitconfig sin cambios"
  else
    mv "$tmp" "$dst"
    log_ok "Actualizado: ${C_DIM}.gitconfig${C_RESET}"
  fi
}

commit_and_push() {
  log_section "Git commit / push"
  cd "$ROOT_DIR"

  echo -e "\n  ${C_BOLD}Estado actual del repositorio:${C_RESET}"
  git status -s
  echo ""
  git diff --stat

  if [[ -z "$(git status --porcelain)" ]]; then
    log_info "No hay cambios para commit."
    return
  fi

  if ! ask_yes_no "¿Revisaste los archivos modificados y querés hacer stage + commit?" "Y"; then
    log_info "Commit cancelado. Revisá los cambios con 'git diff'."
    return
  fi

  git add -A

  local default_msg="backup: dotfiles + dconf $(date +%Y-%m-%d_%H-%M-%S)"
  echo -en "  ${C_BOLD}?${C_RESET}  Mensaje de commit ${C_DIM}[$default_msg]${C_RESET}: "
  read -r commit_msg
  commit_msg="${commit_msg:-$default_msg}"

  git commit -m "$commit_msg"
  log_ok "Commit creado."

  if ask_yes_no "¿Hacer git push ahora?" "Y"; then
    git push
    log_ok "Push completado."
  else
    log_info "Push omitido."
  fi
}

main() {
  local cli_profile=""
  local skip_commit=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --profile)
        cli_profile="${2:-}"
        shift 2
        ;;
      --no-commit)
        skip_commit=1
        shift
        ;;
      *)
        log_error "Argumento desconocido: $1"
        exit 1
        ;;
    esac
  done

  echo -e "\n${C_CYAN}${C_BOLD}════════════════════════════════════${C_RESET}"
  echo -e "${C_CYAN}${C_BOLD}   Backup Configs${C_RESET}"
  echo -e "${C_CYAN}${C_BOLD}════════════════════════════════════${C_RESET}"

  local profile_name
  if [[ -n "$cli_profile" ]]; then
    profile_name="$cli_profile"
    log_info "Perfil especificado por CLI: ${C_BOLD}$profile_name${C_RESET}"
  else
    profile_name="$(select_or_create_profile)"
  fi

  backup_dotfiles "$profile_name"
  backup_dconf "$profile_name"
  backup_gitconfig

  if (( skip_commit == 0 )); then
    if ask_yes_no "¿Hacer commit y/o push en este repo?" "Y"; then
      commit_and_push
    fi
  else
    log_info "Modo --no-commit activo. Revisá con 'git status' y 'git diff'."
  fi

  echo -e "\n${C_GREEN}${C_BOLD}✔ Backup finalizado.${C_RESET}\n"
}

main "$@"
