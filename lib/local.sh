# Sourced by install.sh and the commands: the things that differ between macOS and Windows.
# On Windows the tools run inside WSL, and reach the Windows side (VS Code, its settings,
# Windows' own ssh) through cmd.exe and the /mnt/c paths.

if [ -n "$WSL_DISTRO_NAME" ]; then os=wsl; else os=mac; fi

# winenv NAME: print the value of a Windows environment variable; fails if Windows cannot be reached.
winenv() {
    wincmd=$(wslpath -u 'C:\Windows\System32\cmd.exe' 2>/dev/null) || return
    (cd "${wincmd%/*}" && ./cmd.exe /c echo "%$1%") 2>/dev/null | tr -d '\r' | grep -v '^%'
}

# windir NAME: print the folder a Windows environment variable names, as a path usable inside WSL.
windir() { d=$(winenv "$1") && [ -n "$d" ] && wslpath -u "$d"; }

# vscode_settings: print the path of VS Code's user settings.json.
vscode_settings() {
    if [ $os = wsl ]; then d=$(windir APPDATA) && echo "$d/Code/User/settings.json"
    else echo "$HOME/Library/Application Support/Code/User/settings.json"; fi
}

# find_code: set $code to VS Code's command line program (code.cmd on Windows), or to nothing.
find_code() {
    if [ $os = wsl ]; then
        code=$(command -v code 2>/dev/null); code=${code%/*}/code.cmd
        [ -f "$code" ] && return
        code=$(windir LOCALAPPDATA)/Programs/Microsoft\ VS\ Code/bin/code.cmd
        [ -f "$code" ] && return
        code=$(windir ProgramFiles)/Microsoft\ VS\ Code/bin/code.cmd
        [ -f "$code" ] && return
    else
        code=$(command -v code) && return
        for code in "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
            "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"; do
            [ -x "$code" ] && return
        done
    fi
    code=; return 1
}

# run_code ARGS: run the program found by find_code. On Windows, code.cmd needs cmd.exe; it is
# run from its own folder so that no path with spaces has to survive cmd.exe's quoting.
run_code() {
    if [ $os = wsl ]; then
        wincmd=$(wslpath -u 'C:\Windows\System32\cmd.exe') || return
        (cd "${code%/*}" && "$wincmd" /c code.cmd "$@")
    else
        "$code" "$@"
    fi
}
