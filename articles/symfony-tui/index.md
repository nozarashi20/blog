# Build interactive terminal interfaces with Symfony TUI

Symfony TUI lets you build interactive terminal interfaces in PHP from widgets such as text blocks, input fields and lists. Fabien Potencier introduced the component at [SymfonyLive Paris 2026](https://live.symfony.com/2026-paris/schedule/keynote).

Suppose you have shell access to a server and a log file to investigate, but no web interface like Grafana or Kibana. You want to search for a failed payment, open the error and then go back to the surrounding entries.

Symfony Console gives you `SymfonyStyle` to format output, `ChoiceQuestion` to prompt for a choice and `ProgressBar` to report progress. For this log reader, we need a screen that stays open as we move between the search field, the list and the details of an entry.

We'll start with a minimal Console command, then walk through the complete log reader. We'll use widgets and containers to lay out the screen, key bindings and focus to route input, and a tick callback to read the file between key presses.

## Install Symfony TUI

Symfony TUI 8.2 requires PHP 8.4.1 or later.

```sh
composer require symfony/tui
```

Symfony TUI is experimental. Its API can change in a minor release.

## Display a message in the terminal

The Console command adds a `TextWidget` for the welcome message and registers a listener for the quit keys. It then calls `run()` to start the interactive session.

```php
<?php

namespace App\Command;

use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Tui\Event\InputEvent;
use Symfony\Component\Tui\Input\Keybindings;
use Symfony\Component\Tui\Tui;
use Symfony\Component\Tui\Widget\TextWidget;

#[AsCommand(name: 'app:read-log')]
final class ReadLogCommand
{
    public function __invoke(): int
    {
        $tui = new Tui();
        $tui->add(new TextWidget('Log reader. Press q or Ctrl-C to quit.'));

        $keys = new Keybindings(['quit' => ['q', 'ctrl+c']]);
        $tui->addListener(static function (InputEvent $event) use ($tui, $keys): void {
            if ($keys->matches($event->getData(), 'quit')) {
                $event->stopPropagation();
                $tui->stop();
            }
        });

        $tui->run();

        return Command::SUCCESS;
    }
}
```

In your own Symfony application, save the example as `src/Command/ReadLogCommand.php` and run it in a terminal.

```sh
php bin/console app:read-log
```

`run()` starts TUI's event loop. TUI reads key presses as they happen, redraws the screen, and restores the terminal when the session ends.

`Keybindings` gives `q` and Ctrl-C the same action name, `quit`. When either key matches, the listener calls `stopPropagation()` to keep the key from reaching a widget, then `stop()` to end the loop. `run()` returns and the command exits with `Command::SUCCESS`.

The welcome message ignores keyboard input. Later, when we add a search field, letting a shortcut reach the field could insert it into the query.

<video src="./log-reader-session.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of running the minimal command, displaying the welcome message, and pressing q to return to the shell.">
  <a href="./log-reader-session.mp4">Terminal recording of running the minimal command, displaying the welcome message, and pressing q to return to the shell.</a>
</video>

## Run the log reader

The first command only displays a message. The [demo repository](https://github.com/nozarashi20/log-reader-tui-demo) contains the complete log reader. Its [Console command](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Command/ReadLogCommand.php) checks the file path and starts TUI. [`LogBrowser`](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Tui/LogBrowser.php) builds the screen and connects the widgets to [`LogReader`](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Log/LogReader.php), which reads the file.

Run the demo in a separate directory. The remaining examples are excerpts from `LogBrowser`.

```sh
git clone https://github.com/nozarashi20/log-reader-tui-demo.git
cd log-reader-tui-demo
composer install
php bin/console app:read-log samples/demo.log
```

Without a file argument, the command reads the current environment's log. In development, that is usually `var/log/dev.log`.

## Browse entries and open details

The screen shows a title, a search field, a list of entries, a status line with the session time and a reminder of the shortcuts. `LogBrowser` stacks these widgets in a vertical container so the query stays visible while you scroll. Here's the layout without the shortcut reminder.

```php
$this->title = new TextWidget('Log reader')->setStyle(new Style(bold: true));
$this->status = new TextWidget('Session: 0s');
$this->filter = new InputWidget()->setPrompt('Search file: ');
$this->list = new SelectListWidget([], maxVisible: 8)->expandVertically(true);

$this->browser = new ContainerWidget()
    ->add($this->title)
    ->add($this->filter)
    ->add($this->list)
    ->add($this->status);
```

The list shows up to eight entries at a time, oldest at the top and newest at the bottom. The log reader opens with the newest entry selected. Up and Down move one entry at a time. Left and Right work like Page Up and Page Down. They select the entry just above or below the visible part of the list.

Press Enter to open the selected entry. `LogBrowser` swaps the two containers and gives keyboard focus to the detail widget.

```php
$this->tui->remove($this->browser)->add($this->detailScreen)->setFocus($this->detail);
```

Use Up and Down to scroll through the details. Escape reverses the swap and returns focus to the list. Reusing the same list preserves the selection.

The [log entry formatter](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Log/LogEntry.php) escapes control characters so a log message can't change the terminal colors or move the cursor.

<video src="./log-reader-navigation.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of scrolling through the sample log, opening a payment error with Enter, and returning to the list with Escape.">
  <a href="./log-reader-navigation.mp4">Terminal recording of scrolling through the sample log, opening a payment error with Enter, and returning to the list with Escape.</a>
</video>

## Move between log pages

A log page is the block of entries that `LogReader` loads into the list. It can span many screens. Each page holds up to 500 entries or 256 KiB of log text, whichever limit comes first. `LogReader` uses byte offsets to find the adjacent pages.

At the first entry, press Up, Left or Page Up to load the older page. At the last entry, press Down, Right or Page Down to load the newer page. End takes you to the latest page.

`setItems()` replaces the list and selects the first entry. That's where you want to start on a newer page. When you open the log, press End, start a search or load an older page, `LogBrowser` selects the last entry instead.

```php
$this->list->setItems($items);
if (!$forward && $items !== []) {
    $this->list->setSelectedIndex(\count($items) - 1);
}
```

The sample log has only 12 entries. To try pagination without overwriting your development log, generate 2,500 entries in a temporary directory.

```sh
log_dir=$(mktemp -d)
APP_ENV=dev APP_LOG_DIR="$log_dir" APP_CACHE_DIR="$log_dir/cache" php bin/console app:generate-logs --count=2500
php bin/console app:read-log "$log_dir/dev.log"
```

Watch the selection counter change from `1/500` to `500/500` as Left loads the older page. Right takes you back to `1/500` on the newer page.

<video src="./log-reader-pagination.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Moving back three log pages with Left and forward three pages with Right.">
  <a href="./log-reader-pagination.mp4">Moving back three log pages with Left and forward three pages with Right.</a>
</video>

## Route keys with focus

Should `q` quit the log reader or type the first letter of `query`? It depends on which widget has focus. In `mount()`, `LogBrowser` adds the container to TUI, gives focus to the list and registers a global input listener.

```php
$this->tui->add($this->browser)->setFocus($this->list);
$this->tui->addListener($this->handleInput(...));
$this->tui->onTick($this->tick(...));
```

TUI calls the listener before it sends the key to the focused widget. Here's a simplified version of `handleInput()` with just three bindings. Ctrl-C maps to `interrupt`, `q` to `quit` and `/` to `search`.

```php
private function handleInput(InputEvent $event): void
{
    $data = $event->getData();
    if ($this->keys->matches($data, 'interrupt')) {
        $event->stopPropagation();
        $this->quit();

        return;
    }

    if ($this->tui->getFocus() !== $this->list) {
        return;
    }

    if ($this->keys->matches($data, 'quit')) {
        $event->stopPropagation();
        $this->quit();
    } elseif ($this->keys->matches($data, 'search')) {
        $event->stopPropagation();
        $this->openSearch();
    }
}
```

Ctrl-C quits from any screen because the listener checks it before checking focus. In the list, `q` quits and `/` calls `openSearch()`, which moves focus to the search field. `stopPropagation()` keeps the slash out of the query.

Now type `query`. The listener returns as soon as it sees that the list no longer has focus, so the search field receives the `q` as text. Press Escape to discard your edits and return to the list, or Enter to search.

## Search the whole file

When you press Enter, the submission handler returns focus to the list. A `null` cursor starts the search at the end of the file, so you see the latest matches first.

```php
$this->filter->onSubmit(function (): void {
    $this->tui->setFocus($this->list);
    $this->requestPage(cursor: null, forward: false, query: $this->filter->getValue());
});
```

The search ignores case and covers the whole file. The log reader keeps one page of matches at a time. Use the same navigation keys to browse other pages of matches. Submit an empty query to see all entries again.

On large files, the log reader scans the file in small batches between key presses. With the list focused, Escape cancels a scan in progress. If no scan is running, **Escape quits the log reader**.

<video src="./log-reader-demo.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Searching the sample log for the word “query”, viewing the matching entry and pressing q to quit.">
  <a href="./log-reader-demo.mp4">Searching the sample log for the word “query”, viewing the matching entry and pressing q to quit.</a>
</video>

## Do work between key presses

Leave the unfiltered list focused on its newest entry. Like `tail -f`, the log reader follows the file, even when you aren't pressing any keys. It checks for changes once a second and reloads the latest page when the file changes. Select any other entry to pause automatic reloads.

The `onTick()` callback registered in `mount()` makes this possible. When the elapsed time changes by a second, `LogBrowser::tick()` updates the session time in the status line and checks whether to refresh the file. Here's the method without error handling.

```php
private function tick(): ?bool
{
    $seconds = (int) ((hrtime(true) - $this->startedAt) / 1_000_000_000);
    if ($seconds !== $this->seconds) {
        $this->seconds = $seconds;
        $this->renderStatus();
        if ($this->scan === null && $this->isFollowing()) {
            $this->refreshLatest();
        }
    }

    if ($this->scan !== null) {
        $deadline = hrtime(true) + 5_000_000;
        while ($this->scan->valid()) {
            $this->scan->next();
            if (hrtime(true) >= $deadline) {
                return true;
            }
        }
        $this->scan = null;
    }

    return $this->scan === null ? null : true;
}
```

A scan is a PHP generator. After each batch, `tick()` checks whether it has spent five milliseconds on the scan. If so, it returns `true` to request another tick soon. TUI can process input and redraw the screen before the scan resumes.

Once the scan finishes, `tick()` returns `null`. TUI resumes idle polling, so the clock and file checks keep running. Returning `false` would disable idle polling.

## Conclusion

The log reader runs inside a Console command. Widgets and containers keep the search field and results on screen together. Key bindings, a global listener and focus let the same key act as a shortcut or enter text. A tick callback gives the log reader time to scan the file while you navigate.

Try the [demo](https://github.com/nozarashi20/log-reader-tui-demo) with your own logs, or explore the other widgets in the [Symfony TUI documentation](https://symfony.com/doc/current/tui.html).
