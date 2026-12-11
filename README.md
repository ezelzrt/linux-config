# linux-config

Repositorio de dotfiles y configuración visual para Ubuntu/GNOME usando Git como backup central.

## Uso rápido (Bootstrap desde pendrive)

Si tenés `bootstrap_linux_config.sh` en un pendrive:

```bash
bash bootstrap_linux_config.sh
```

Clona el repo, instala git si hace falta y lanza el manager interactivo automáticamente.

## Estructura

- `init.sh`: manager interactivo de scripts.
- `scripts/setup_base.sh`: setup base interactivo (apt + `gh` + `fastfetch`, Kitty, Yazi, Docker, NVM/Node, `uv`, Go, apps desktop/Snap/Flatpak, herramientas IA: Claude CLI/Desktop, OpenCode CLI/Desktop, Antigravity; Steam, Mesen, NetBird, Git profile, CoreCtrl).
- `scripts/setup_shell_ui.sh`: setup de terminal/UI por componentes (Zsh, plugins, Starship, Kitty, Fastfetch, GNOME base, instalación y config de extensiones).
- `scripts/backup_configs.sh`: backup por perfil de dotfiles (`.zshrc`, `.bashrc`, `.profile`, `starship*.toml`, `kitty/`, `fastfetch/`, `.zsh_funcs/`) + `dconf` sanitizado + preview de `git status`/`diff` antes de commit/push.
- `profiles/`: perfiles reutilizables con `dotfiles/`, `dconf/` e `img/`.
- `dotfiles/`: archivos globales versionados (ej. Git).
- `bootstrap_linux_config.sh`: script de arranque rápido (para pendrive, versionado en git).
