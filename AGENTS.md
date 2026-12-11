# AGENTS.md

## Qué es este repo
Repositorio **público** (`ezelzrt/linux-config`) para replicar y resguardar el entorno personal de Ubuntu/GNOME.
Filosofía: Bash puro (`set -euo pipefail`), interactivo (`ask_yes_no`), simple y portable (sin Ansible/Nix/Stow).

## Estructura
- `bootstrap_linux_config.sh` / `init.sh`: arranque desde pendrive y menú principal.
- `scripts/setup_base.sh`: instaladores interactivos (apt, terminal, dev, apps desktop/Snap/Flatpak, IA, gaming/extras, Git, CoreCtrl).
- `scripts/setup_shell_ui.sh`: aplica terminal (Zsh, Oh My Zsh, Starship, Kitty, Fastfetch) y GNOME (`dconf` + extensiones) por perfil.
- `scripts/backup_configs.sh`: resguarda dotfiles, `dconf` sanitizado y `.gitconfig` en un perfil (`--profile <nombre>`, `--no-commit`).
- `profiles/<nombre>/`: perfiles (`default`, `notebook-profile`) con `dotfiles/`, `dconf/` e `img/`.
- `dotfiles/git/.gitconfig`: config global de Git.
- `configs/`: configs extra (ej. perfil CoreCtrl).

## Reglas clave (repo público)
- **Cero secretos**: nunca versionar tokens, API keys, claves SSH/GPG ni estado/credenciales de herramientas IA (`.credentials.json`, `.claude.json`, `auth.json`, `history.jsonl`, `*.sqlite`). Para herramientas IA mantener solo instaladores.
- **Placeholders obligatorios**:
  - Usuario y home en dotfiles: `NOMBRE_USUARIO_PLACEHOLDER` y `HOME_PLACEHOLDER`.
  - Monitor en `dconf`: `CONNECTOR_PLACEHOLDER` (reemplazar antes del genérico) y `MONITOR_PLACEHOLDER`.
  - `.gitconfig`: usar `~/` en lugar de `$HOME/`.
- **Privacidad en `dconf`**: `gnome-settings.dconf` debe filtrar `portal/filechooser`, `nm-applet/eap`, `deja-dup`, `desktop/notifications/application`, `gsconnect`/`kdeconnect` y excluir `shell/extensions` (que vive aparte en `gnome-extensions.dconf`).
- **Imágenes**: sin metadata EXIF/GPS y evitar duplicados pesados.

## Convenciones de scripts
- Funciones capturadas por `$(...)` (`select_profile`, `select_or_create_profile`) deben mandar logs y prompts a `stderr` (`>&2`).
- Detección de monitor: `gnome-randr` primero (Wayland), fallback a `xrandr` ignorando `XWAYLAND`.
- En `setup_shell_ui.sh`: instalar extensiones GNOME antes de aplicar `gnome-extensions.dconf`.
- Preferir repos oficiales o GitHub `releases/latest` antes que URLs con versiones hardcodeadas.
- Extras específicos de PC principal (gaming, VPN, CoreCtrl, Go, Rust) llevan default `"N"`.

## Verificación antes de commitear
```bash
bash -n init.sh bootstrap_linux_config.sh scripts/*.sh
./scripts/backup_configs.sh --profile default --no-commit
grep -rnE "(/home/[^N]|token|secret|password|passwd|api[_-]?key|ghp_|sk-|AIza|BEGIN .* PRIVATE)" profiles/ dotfiles/ configs/ scripts/
```
Revisar siempre `git status -s` y `git diff --stat` antes de confirmar commit/push.
