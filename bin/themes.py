#!/usr/bin/env python3
"""Download theme assets and switch the repository's application themes."""

import argparse
import io
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile


ROOT = Path(__file__).resolve().parents[1]
CATPPUCCIN = ("latte", "frappe", "macchiato", "mocha")
VARIANTS = [f"catppuccin-{name}" for name in CATPPUCCIN] + [
    f"gruvbox-{mode}{suffix}"
    for mode in ("light", "dark")
    for suffix in ("", "-soft", "-hard")
]
ANSI = ("Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White")
GRUVBOX_VERSION = "1.29.1"
GRUVBOX_URL = (
    "https://jdinhlife.gallery.vsassets.io/_apis/public/gallery/publisher/jdinhlife/"
    f"extension/gruvbox/{GRUVBOX_VERSION}/assetbyname/Microsoft.VisualStudio.Services.VSIXPackage"
)


def write(path, text):
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(text)
        temporary.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o644)
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def normalize(name):
    name = re.sub(r"^(gruvbox-(?:light|dark))-medium$", r"\1", name)
    if name not in VARIANTS:
        raise ValueError(f"unknown theme: {name}. Use --list to see supported variants")
    return name


def metadata(name):
    family, variant = name.split("-", 1)
    light = variant == "latte" or variant.startswith("light")
    contrast = variant.split("-", 1)[1] if "-" in variant else "medium"
    label = name.replace("-", " ").title()
    if family == "gruvbox" and contrast == "medium":
        label += " Medium"
    return family, variant, light, contrast, label


def blend(foreground, background, amount):
    a = bytes.fromhex(foreground.lstrip("#")[:6])
    b = bytes.fromhex(background.lstrip("#")[:6])
    return "#" + "".join(f"{round(x * amount + y * (1 - amount)):02x}" for x, y in zip(a, b))


def palette(name):
    path = ROOT / "themes/ghostty" / f"{name}.conf"
    if not path.is_file():
        raise ValueError(f"missing theme asset: {path}. Run: python3 bin/themes.py download")
    colors = {}
    for line in path.read_text().splitlines():
        match = re.fullmatch(r"([\w-]+)\s*=\s*(?:([0-9]+)=)?#?([0-9a-fA-F]{6})", line)
        if match:
            key, index, value = match.groups()
            colors[f"color{index}" if index else key] = "#" + value.lower()
    for key in ("background", "foreground", *(f"color{i}" for i in range(16))):
        if key not in colors:
            raise ValueError(f"missing {key} in {path}")
    return colors


def download():
    data = urllib.request.urlopen(GRUVBOX_URL, timeout=30).read()
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        write(ROOT / ".vscode/themes/gruvbox/LICENSE", archive.read("extension/LICENSE.txt").decode())
        for name in VARIANTS:
            if not name.startswith("gruvbox-"):
                continue
            _, variant, light, contrast, label = metadata(name)
            source_name = f"gruvbox-{'light' if light else 'dark'}-{contrast}"
            source = archive.read(f"extension/themes/{source_name}.json").decode()
            write(ROOT / ".vscode/themes/gruvbox" / f"{source_name}.json", source)
            theme = json.loads(source)
            colors = theme["colors"]
            bg = colors["terminal.background"]
            fg = colors["terminal.foreground"]
            cursor = colors.get("terminalCursor.foreground", fg)
            selection = colors["editor.selectionBackground"]
            if len(selection) == 9:
                selection = blend(selection, bg, int(selection[-2:], 16) / 255)
            lines = [f"# {label}", f"# source: jdinhlife.gruvbox {GRUVBOX_VERSION}"]
            for i in range(16):
                key = f"terminal.ansi{'Bright' if i >= 8 else ''}{ANSI[i % 8]}"
                lines.append(f"palette = {i}={colors[key]}")
            lines += [f"background = {bg}", f"foreground = {fg}", f"cursor-color = {cursor}",
                      f"cursor-text = {bg}", f"selection-background = {selection}",
                      f"selection-foreground = {fg}"]
            write(ROOT / "themes/ghostty" / f"{name}.conf", "\n".join(lines) + "\n")
            textmate = {
                "name": label,
                "settings": [{"settings": {"background": bg, "foreground": fg, "caret": cursor,
                                             "selection": selection}}, *theme["tokenColors"]],
            }
            path = ROOT / ".config/bat/themes" / f"{label}.tmTheme"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(plistlib.dumps(textmate, sort_keys=False))
    for name in CATPPUCCIN:
        source = ROOT / "themes/ghostty/themes" / f"catppuccin-{name}.conf"
        destination = ROOT / "themes/ghostty" / f"catppuccin-{name}.conf"
        if source.is_file():
            source.rename(destination)
        if not destination.is_file():
            url = f"https://raw.githubusercontent.com/catppuccin/ghostty/b0b03ccee7ae8f16b13bd4fdfe267616defdb2b7/themes/catppuccin-{name}.conf"
            write(destination, urllib.request.urlopen(url, timeout=20).read().decode())
    old = ROOT / "themes/ghostty/themes"
    if old.is_dir() and not any(old.iterdir()):
        old.rmdir()
    delta = []
    for name in VARIANTS:
        colors = palette(name)
        _, _, light, _, label = metadata(name)
        if name.startswith("gruvbox-"):
            syntax_theme = "gruvbox-light" if light else "gruvbox-dark"
            delta.append(f'[delta "{name}"]\n\tlight = {str(light).lower()}\n\tsyntax-theme = {syntax_theme}\n'
                         f'\tminus-style = syntax "{blend(colors["color1"], colors["background"], 0.1)}"\n'
                         f'\tplus-style = syntax "{blend(colors["color2"], colors["background"], 0.1)}"\n')
        template = json.loads((ROOT / ".config/opencode/themes/catppuccin-macchiato-transparent.json").read_text())
        mapping = {
            "rosewater": colors.get("cursor-color", colors["foreground"]), "flamingo": colors["color9"],
            "pink": colors["color13"], "mauve": colors["color5"], "red": colors["color1"],
            "maroon": colors["color9"], "peach": colors["color11"], "yellow": colors["color3"],
            "green": colors["color2"], "teal": colors["color6"], "sky": colors["color14"],
            "sapphire": colors["color12"], "blue": colors["color4"], "lavender": colors["color12"],
            "text": colors["foreground"], "base": colors["background"],
        }
        for key in template["defs"]:
            template["defs"][key] = mapping.get(key, blend(colors["foreground"], colors["background"], 0.45))
        for key in ("diffAddedBg", "diffAddedLineNumberBg"):
            template["theme"][key] = blend(colors["color2"], colors["background"], 0.1)
        for key in ("diffRemovedBg", "diffRemovedLineNumberBg"):
            template["theme"][key] = blend(colors["color1"], colors["background"], 0.1)
        write(ROOT / ".config/opencode/themes" / f"{name}.json", json.dumps(template, indent=2) + "\n")
    write(ROOT / ".config/delta/themes/gruvbox.gitconfig", "\n".join(delta))
    print("Downloaded all six Gruvbox variants and prepared application themes.")


def replace(text, pattern, replacement, path):
    result, count = re.subn(pattern, lambda match: replacement(match), text, flags=re.MULTILINE)
    if count != 1:
        raise ValueError(f"expected one theme setting in {path}, found {count}")
    return result


def editor_settings(text, label, icons, path):
    for key, value in (("workbench.colorTheme", label), ("workbench.iconTheme", icons)):
        pattern = rf'("{re.escape(key)}"\s*:\s*")([^"]*)(")'
        if re.search(pattern, text):
            text = replace(text, pattern, lambda match: match[1] + value + match[3], path)
        else:
            text, count = re.subn(r"^(\s*\{)", lambda match: match[1] + f'\n  "{key}": {json.dumps(value)},', text, count=1, flags=re.MULTILINE)
            if not count:
                raise ValueError(f"expected a settings object in {path}")
    return text


def kitty(colors, label):
    lines = [f"# {label}", f'foreground {colors["foreground"]}', f'background {colors["background"]}',
             f'cursor {colors.get("cursor-color", colors["foreground"])}',
             f'cursor_text_color {colors["background"]}',
             f'selection_background {colors["selection-background"]}',
             f'selection_foreground {colors["selection-foreground"]}']
    lines += [f'color{i} {colors[f"color{i}"]}' for i in range(16)]
    for key, color in {"active_border_color": colors["color4"], "inactive_border_color": colors["color8"],
                       "url_color": colors["color4"], "bell_border_color": colors["color3"],
                       "wayland_titlebar_color": "system", "macos_titlebar_color": "system",
                       "active_tab_background": colors["background"], "active_tab_foreground": colors["foreground"],
                       "inactive_tab_background": colors["background"], "inactive_tab_foreground": colors["color8"],
                       "tab_bar_background": colors["background"],
                       "mark1_foreground": colors["background"], "mark1_background": colors["color4"],
                       "mark2_foreground": colors["background"], "mark2_background": colors["color5"],
                       "mark3_foreground": colors["background"], "mark3_background": colors["color6"]}.items():
        lines.append(f"{key} {color}")
    return "\n".join(lines) + "\n"


def tmux(colors, name):
    bg, fg = colors["background"], colors["foreground"]
    mapping = {"bg": bg, "fg": fg, "rosewater": colors.get("cursor-color", fg),
               "flamingo": colors["color9"], "pink": colors["color13"], "mauve": colors["color5"],
               "red": colors["color1"], "maroon": colors["color9"], "peach": colors["color11"],
               "yellow": colors["color3"], "green": colors["color2"], "teal": colors["color6"],
               "sky": colors["color14"], "sapphire": colors["color12"], "blue": colors["color4"],
               "lavender": colors["color12"]}
    for key, amount in {"subtext_1": .8, "subtext_0": .7, "overlay_2": .6, "overlay_1": .5,
                        "overlay_0": .4, "surface_2": .3, "surface_1": .2, "surface_0": .1,
                        "mantle": .05, "crust": .1}.items():
        mapping[key] = blend(fg, bg, amount)
    return f"set -g @theme '{name}'\n" + "".join(f'set -g @thm_{key} "{value}"\n' for key, value in mapping.items())


def update(name, reload_apps):
    name = normalize(name)
    family, variant, light, contrast, label = metadata(name)
    colors = palette(name)
    for asset in [ROOT / ".config/opencode/themes" / f"{name}.json", ROOT / ".config/bat/themes" / f"{label}.tmTheme"]:
        if not asset.is_file():
            raise ValueError(f"missing theme asset: {asset}. Run: python3 bin/themes.py download")
    changes = {}
    def setting(relative, pattern, value):
        path = ROOT / relative
        source = changes.get(path, path.read_text())
        changes[path] = replace(source, pattern, lambda m: m[1] + value + m[3], path)
    setting('.config/nvim/lua/theme.lua', r'(  name = ")([^"]+)(",)', name)
    setting('.config/nvim/lua/theme.lua', r'(  border = ")(#[0-9a-fA-F]{6})(",)', colors["color4"])
    setting('.config/ghostty/config', r'(^theme\s*=\s*)(.+)($)', f"{name}.conf")
    if family == "catppuccin":
        herdr_theme = "catppuccin-latte" if variant == "latte" else "catppuccin"
    else:
        herdr_theme = "gruvbox-light" if light else "gruvbox"
    setting('.config/herdr/config.toml', r'(^name = ")([^"]+)(")', herdr_theme)
    herdr = ROOT / '.config/herdr/config.toml'
    text = changes[herdr]
    section = re.search(r"(?ms)^\[theme\.custom\]\n(.*?)(?=^\[|\Z)", text)
    content = section[1] if section else ""
    for key, value in {
        "panel_bg": colors["background"],
        "accent": colors["color4"],
        "overlay0": colors["color8"],
    }.items():
        line = f'{key} = "{value}"'
        content, count = re.subn(rf"^{key}\s*=.*$", line, content, count=1, flags=re.MULTILINE)
        if not count:
            content = line + "\n" + content
    if section:
        changes[herdr] = text[:section.start(1)] + content + text[section.end(1):]
    else:
        changes[herdr] = text.rstrip() + '\n\n[theme.custom]\n' + content
    hunk = name if family == 'catppuccin' else f'gruvbox-{"light" if light else "dark"}-{contrast}'
    setting('.config/hunk/config.toml', r'(^theme = ")([^"]+)(")', hunk)
    setting('.config/worktrunk/config.toml', r'(--features=)([\w-]+)(\s)', name)
    setting('.gitconfig', r'(^\s*features = )([\w-]+)($)', name)
    setting('.gitconfig', r'(^\s*light = )(true|false)([^\n]*)', str(light).lower())
    setting('.vscode/settings.json', r'("workbench.colorTheme": ")([^"]+)(")', label)
    setting('.vscode/settings.json', r'("workbench.iconTheme": ")([^"]+)(")', name if family == 'catppuccin' else 'gruvbox-material-icon-theme')
    setting('.config/kitty/kitty.conf', r'(^# )((?:Catppuccin|Gruvbox)[^\n]*)(\ninclude current-theme.conf)', label)
    changes[ROOT / '.config/kitty/current-theme.conf'] = kitty(colors, label)
    changes[ROOT / '.config/tmux/current-theme.conf'] = tmux(colors, name)
    bat = ROOT / '.config/bat/config'
    bat_config = bat.read_text() if bat.is_file() else ''
    if re.search(r'^--theme(?:=|\s+)', bat_config, re.MULTILINE):
        changes[bat] = replace(bat_config, r'(^--theme(?:=|\s+))([^\n]+)($)',
                               lambda match: match[1] + json.dumps(label) + match[3], bat)
    else:
        changes[bat] = bat_config.rstrip() + ('\n' if bat_config.strip() else '') + f'--theme="{label}"\n'
    tui = ROOT / '.config/opencode/tui.json'
    data = json.loads(tui.read_text()); data['theme'] = name
    changes[tui] = json.dumps(data, indent=2) + '\n'
    home = Path.home()
    icons = name if family == 'catppuccin' else 'gruvbox-material-icon-theme'
    for parent in [home / '.config', home / 'Library/Application Support']:
        for editor in ['Code', 'Cursor']:
            path = parent / editor / 'User/settings.json'
            if path.parent.is_dir():
                changes[path] = editor_settings(path.read_text() if path.is_file() else '{}', label, icons, path)
    for path, contents in changes.items():
        write(path, contents)
    custom = Path.home() / '.tmux/catppuccin/tmux/themes/catppuccin_custom_tmux.conf'
    if custom.parent.is_dir():
        subprocess.run(['zsh', '-c', 'source "$1/utils.sh"; dotfiles_backup_and_symlink "$1/.config/tmux/current-theme.conf" "$2"',
                        'update-theme', str(ROOT), str(custom)], check=True)
    print(f"Configured {name} in Neovim, Ghostty, Kitty, tmux, Herdr, Hunk, bat, Delta, Worktrunk, OpenCode and VS Code.")
    print(f"Rex import: {ROOT / 'themes/ghostty' / (name + '.conf')}")
    if reload_apps:
        reload_applications(colors, light)


def running(command):
    if not shutil.which(command[0]):
        return False
    try:
        return subprocess.run(command, capture_output=True, timeout=3).returncode == 0
    except subprocess.TimeoutExpired:
        print(f"{command[0]} did not respond. Its config has been updated.", file=sys.stderr)
        return False


def reload_applications(colors, light):
    commands = [("bat", ["bat", "cache", "--build"])]
    if running(['tmux', 'has-session']):
        commands.append(('tmux', ['tmux', 'source-file', str(ROOT / '.config/tmux/tmux.conf')]))
    if running(['herdr', 'status', 'server']):
        commands.append(('herdr', ['herdr', 'server', 'reload-config']))
    if running(['nvim', '--server', '127.0.0.1:6666', '--remote-expr', '1']):
        expression = 'luaeval("(function() vim.opt.rtp:prepend(_A); package.loaded.theme = nil; return require([[theme]]).reload() end)()", ' + json.dumps(str(ROOT / '.config/nvim')) + ')'
        commands.append(('Neovim', ['nvim', '--server', '127.0.0.1:6666', '--remote-expr', expression]))
    if shutil.which('rex') and os.environ.get('REX_SESSION') and os.environ.get('REX_BLOCK'):
        arguments = {
            'session_id': os.environ['REX_SESSION'],
            'block_id': os.environ['REX_BLOCK'],
            'args': {
                'background': colors['background'], 'foreground': colors['foreground'],
                'cursor': colors.get('cursor-color', colors['foreground']),
                'scheme': 'light' if light else 'dark',
                'palette': [f'{i}={colors[f"color{i}"]}' for i in range(16)],
            },
        }
        commands.append(('current Rex terminal', ['rex', '--autostart=false', 'api', 'call',
                          'com.superlogical.terminal.set_theme', json.dumps(arguments)]))
    for label, command in commands:
        if not shutil.which(command[0]):
            continue
        try:
            result = subprocess.run(command, capture_output=True, text=True, timeout=15)
        except subprocess.TimeoutExpired:
            print(f"{label} reload timed out. Its config has been updated.", file=sys.stderr)
            continue
        if result.returncode or (label == 'tmux' and result.stderr.strip()):
            print(f"{label} reload failed: {result.stderr.strip()}", file=sys.stderr)
        else:
            print(f"Reloaded {label}.")
    print("Reopen Hunk reviews and reload desktop terminal/editor windows to apply their updated configs.")


def main():
    parser = argparse.ArgumentParser(prog='update_theme.sh', description=__doc__)
    parser.add_argument('variant', nargs='?')
    parser.add_argument('--list', action='store_true', help='list supported variants')
    parser.add_argument('--no-reload', action='store_true', help='update config files without reloading running apps')
    args = parser.parse_args()
    if args.list:
        print('\n'.join(VARIANTS)); return
    if not args.variant:
        parser.error('provide a theme variant or --list')
    try:
        if args.variant == 'download':
            download()
        else:
            update(args.variant, not args.no_reload)
    except (ValueError, OSError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Theme update failed: {error}\n")


if __name__ == '__main__':
    main()
