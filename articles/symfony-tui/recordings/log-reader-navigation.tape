# Run from the log-reader-tui-demo project next to blog, after composer install.
Output ../blog/articles/symfony-tui/log-reader-navigation.mp4

Require php

Set Shell "zsh"
Set FontFamily "JetBrains Mono"
Set FontSize 20
Set Width 1180
Set Height 760
Set Padding 16
Set Framerate 30
# Mocha with ANSI color 8 brightened for the list descriptions.
Set Theme { "name": "Catppuccin Mocha", "background": "#1e1e2e", "foreground": "#cdd6f4", "cursor": "#f5e0dc", "selection": "#353749", "black": "#45475a", "red": "#f38ba8", "green": "#a6e3a1", "yellow": "#f9e2af", "blue": "#89b4fa", "magenta": "#f5c2e7", "cyan": "#94e2d5", "white": "#a6adc8", "brightBlack": "#a6adc8", "brightRed": "#f38ba8", "brightGreen": "#a6e3a1", "brightYellow": "#f9e2af", "brightBlue": "#89b4fa", "brightMagenta": "#f5c2e7", "brightCyan": "#94e2d5", "brightWhite": "#bac2de" }
Set TypingSpeed 35ms
Env ZDOTDIR "."

Hide
Type "export PS1='$ '"
Enter
Ctrl+L
Sleep 300ms
Show

Sleep 500ms
Type `php bin/console app:read-log samples/demo.log`
Enter
Sleep 2s
Up@150ms 9
Sleep 1.2s
Down@150ms 5
Sleep 700ms
Enter
Sleep 1.5s
Escape
Sleep 1.5s
