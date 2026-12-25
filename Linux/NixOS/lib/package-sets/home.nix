{
  pkgs,
  pkgs-stable ? pkgs,
}:

{
  apiTools = with pkgs; [
    yaak
    sqlit-tui
    ngrok
  ];
  containers = [ ];
  desktop = with pkgs; [
    spotify
    telegram-desktop
    vesktop
    vscode
    wpsoffice
    zathura
    loupe
    mpv
    obsidian
  ];
  dev = with pkgs; [
    claude-desktop
    claude-code
    codex
  ];
  personal = with pkgs; [
    happ
    pkgs-stable.onlyoffice-desktopeditors
    anytype
    insomnia
    dbeaver-bin
    pkgs-stable.pgbadger
    warp-terminal
    termius
    datagrip
    code-cursor
    zed-editor-fhs
    qtcreator
    antigravity-ide
    pkgs-stable.antigravity-cli
    ollama
    pkgs-stable.opencode
    pkgs-stable.opencode-claude-auth
    pkgs-stable.opencode-desktop
    flutter
    pkgs-stable.android-studio
    pkgs-stable.android-tools
    scrcpy
    jython
  ];
  games = with pkgs; [
    pkgs-stable.lutris
    heroic
  ];
  media = with pkgs; [
    cava
    libcava
    aubio
    gpu-screen-recorder
    pwvucontrol
    pavucontrol
    pamixer
  ];
  misc = with pkgs; [
    libqalculate
    qalculate-gtk
    bulky
    nemo
    app2unit
    cmatrix
    tmux
    herdr
    zellij
    drawing
    ksnip
    pinta
  ];
}
