# Run from the log-reader-tui-demo project next to blog, after composer install.
Output ../blog/articles/symfony-tui/log-reader-pagination.gif

Require php

Set Shell "zsh"
Set FontFamily "JetBrains Mono"
Set FontSize 20
Set Width 1180
Set Height 540
Set Padding 16
Set Framerate 15
# Mocha with ANSI color 8 brightened for the list descriptions.
Set Theme { "name": "Catppuccin Mocha", "background": "#1e1e2e", "foreground": "#cdd6f4", "cursor": "#f5e0dc", "selection": "#353749", "black": "#45475a", "red": "#f38ba8", "green": "#a6e3a1", "yellow": "#f9e2af", "blue": "#89b4fa", "magenta": "#f5c2e7", "cyan": "#94e2d5", "white": "#a6adc8", "brightBlack": "#a6adc8", "brightRed": "#f38ba8", "brightGreen": "#a6e3a1", "brightYellow": "#f9e2af", "brightBlue": "#89b4fa", "brightMagenta": "#f5c2e7", "brightCyan": "#94e2d5", "brightWhite": "#bac2de" }
Set TypingSpeed 35ms
Env ZDOTDIR "."

Hide
Type `log_dir=$(mktemp -d -t log-reader-vhs.XXXXXXXX)`
Enter
Type `APP_ENV=dev APP_LOG_DIR="$log_dir" APP_CACHE_DIR="$log_dir/cache" php bin/console app:generate-logs --count=2500`
Enter
Sleep 1s
Type `APP_ENV=dev APP_LOG_DIR="$log_dir" APP_CACHE_DIR="$log_dir/cache" php bin/console app:read-log "$log_dir/dev.log"`
Enter
Sleep 1s
Show
Sleep 2s

# Show the start of the scroll and both sides of each page boundary.
# Hide the repeated keypresses that traverse the middle of a page.

Left
Sleep 650ms
Hide
Left@20ms 98
Sleep 250ms
Show
Sleep 600ms
Left
Sleep 700ms
Left
Sleep 1.6s

Left
Sleep 650ms
Hide
Left@20ms 98
Sleep 250ms
Show
Sleep 600ms
Left
Sleep 700ms
Left
Sleep 1.6s

Left
Sleep 650ms
Hide
Left@20ms 98
Sleep 250ms
Show
Sleep 600ms
Left
Sleep 700ms
Left
Sleep 1.6s

# The selection is already at the end of this page.
Right
Sleep 1.6s

Right
Sleep 650ms
Hide
Right@20ms 122
Sleep 250ms
Show
Sleep 600ms
Right
Sleep 700ms
Right
Sleep 1.6s

Right
Sleep 650ms
Hide
Right@20ms 122
Sleep 250ms
Show
Sleep 600ms
Right
Sleep 700ms
Right
Sleep 1.6s

# Return to the newest entry for the loop.
Right
Sleep 650ms
Hide
Right@20ms 123
Sleep 250ms
Show
Sleep 1s
Hide
Type "q"
Sleep 300ms
