# Build interactive terminal interfaces with Symfony TUI

Symfony TUI lets you build interactive terminal interfaces in PHP from widgets such as text blocks, input fields and lists. Fabien Potencier introduced the component at [SymfonyLive Paris 2026](https://live.symfony.com/2026-paris/schedule/keynote).

Suppose you have shell access to a server and a log file to investigate, but no web interface like Grafana or Kibana. You want to search for a failed payment, open the error and then go back to the surrounding entries.

We'll start with a minimal Console command, then walk through a complete log reader. We'll use widgets and containers to lay out the screen, key bindings and focus to route input, and a tick callback to read the file between key presses.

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

`Keybindings` gives `q` and Ctrl-C the same action name, `quit`. When either key matches, the listener calls `stop()` to end the loop. `run()` returns and the command exits with `Command::SUCCESS`.

<video src="./log-reader-session.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of running the minimal command, displaying the welcome message, and pressing q to return to the shell.">
  <a href="./log-reader-session.mp4">Terminal recording of running the minimal command, displaying the welcome message, and pressing q to return to the shell.</a>
</video>

## Run the log reader

The first command only displays a message. The [demo repository](https://github.com/nozarashi20/log-reader-tui-demo) contains the complete log reader. Its [Console command](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Command/ReadLogCommand.php) checks the file path and starts TUI. [`LogBrowser`](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Tui/LogBrowser.php) builds the screen and connects the widgets to [`LogReader`](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Log/LogReader.php), which reads the file.

Run the demo in a separate directory.

```sh
git clone https://github.com/nozarashi20/log-reader-tui-demo.git
cd log-reader-tui-demo
composer install
php bin/console app:read-log samples/demo.log
```

Without a file argument, the command reads the current environment's log. In development, that is usually `var/log/dev.log`.

## How the log reader works

Before calling `run()`, the command calls `LogBrowser::mount()` to put the widgets on screen and register two callbacks. The event loop calls `handleInput()` when you press a key and `tick()` even when the keyboard is idle.

```mermaid
flowchart TD
    cmd["ReadLogCommand"] -->|run| tui["Tui event loop"]
    tui -->|key press| input["LogBrowser::handleInput()"]
    input -->|if propagation continues| widget["Focused widget"]
    tui -->|tick| tick["LogBrowser::tick()"]
    tick -->|read a batch| reader["LogReader::scanPage()"]
```

A search uses both paths. The search field handles Enter and requests a page of matches. On the next tick, `LogBrowser` starts reading the file with `LogReader`. The following excerpts from `LogBrowser` show how the pieces fit together.

## Browse entries and open details

The screen shows a title, a search field, a list of entries, a status line with the session time and a reminder of the shortcuts. `LogBrowser` stacks these widgets in a vertical container so the query stays visible while you scroll. A second container holds the title and full text of the selected entry. The example omits the shortcut reminders on both screens.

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

$this->detailTitle = new TextWidget('')->setStyle(new Style(bold: true));
$this->detail = new LogDetailWidget();
$this->detailScreen = new ContainerWidget()
    ->add($this->detailTitle)
    ->add($this->detail);
```

The list shows up to eight entries at a time, oldest at the top and newest at the bottom. The log reader opens with the newest entry selected. Up moves the selection to the entry above, and Down moves it to the entry below. Left and Right work like Page Up and Page Down, moving the selection one screen up or down.

Press Enter in the list. `handleInput()` calls `openDetail()`, which fills in the title and text, replaces the list screen with `$this->detailScreen` and gives the detail widget keyboard focus.

```php
$this->tui->remove($this->browser)->add($this->detailScreen)->setFocus($this->detail);
```

Use Up and Down to scroll through the details. When you press Escape, the global listener restores the list screen and returns focus to the list. Reusing the same list preserves the selection.

The demo escapes control characters in log text, so a crafted log line cannot change colors or move the cursor in your terminal.

<video src="./log-reader-navigation.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of scrolling through the sample log, opening a payment error with Enter, and returning to the list with Escape.">
  <a href="./log-reader-navigation.mp4">Terminal recording of scrolling through the sample log, opening a payment error with Enter, and returning to the list with Escape.</a>
</video>

## Move between log pages

A log page is the block of entries that `LogReader` loads into the list. It can span many screens. Each page holds up to 500 entries or 256 KiB of log text, whichever limit comes first. `LogReader` uses byte offsets to find the adjacent pages.

At the first entry, `handleInput()` intercepts Up, Left or Page Up to load the older page. At the last entry, press Down, Right or Page Down to load the newer page. End takes you to the latest page.

`setItems()` replaces the list and selects the first entry. That's where you want to start on a newer page. When you open the log, press End, start a search or load an older page, `LogBrowser` selects the last entry instead.

```php
$this->list->setItems($items);
if (!$forward && $items !== []) {
    $this->list->setSelectedIndex(\count($items) - 1);
}
```

Both `setItems()` and `setText()` trigger a redraw. You don't need to call `requestRender()` yourself.

The sample log has only 12 entries, too few to fill a page. To try pagination, append 2,500 entries to the development log.

```sh
php bin/console app:generate-logs --count=2500
php bin/console app:read-log
```

In the recording, the selection counter changes from `1/500` to `500/500` when an older page loads, and from `500/500` to `1/500` when a newer page loads.

<video src="./log-reader-pagination.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of moving back three log pages with Left and forward three pages with Right.">
  <a href="./log-reader-pagination.mp4">Terminal recording of moving back three log pages with Left and forward three pages with Right.</a>
</video>

## Route keys with focus

Should `q` quit the log reader or type the first letter of `query`? It depends on which widget has focus. In `mount()`, `LogBrowser` adds the container to TUI, gives focus to the list and registers a global input listener.

```php
$this->tui->add($this->browser)->setFocus($this->list);
$this->tui->addListener($this->handleInput(...));
$this->tui->onTick($this->tick(...));
```

The `LogBrowser` constructor maps keys to action names. Here are the three bindings we'll use in the listener.

```php
$this->keys = new Keybindings([
    'interrupt' => ['ctrl+c'],
    'quit' => ['q'],
    'search' => ['/'],
]);
```

TUI calls `handleInput()` before it passes the key to the focused widget. When the listener handles a shortcut, it calls `stopPropagation()` to keep the same key press from reaching a widget. This simplified listener only handles those three actions.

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

        return;
    }

    if ($this->keys->matches($data, 'search')) {
        $event->stopPropagation();
        $this->openSearch();
    }
}
```

Ctrl-C quits from any screen because the listener checks it before checking focus. In the list, `q` quits and `/` calls `openSearch()`, which moves focus to the search field. `stopPropagation()` keeps the slash out of the query.

Now type `query`. The listener returns as soon as it sees that the list no longer has focus, so the search field receives the `q` as text. Press Escape to discard your edits and return to the list, or Enter to search.

## Search the whole file

When the search field has focus, `handleInput()` lets Enter reach the field. Its submission handler returns focus to the list. With a `null` cursor and `forward: false`, the search starts at the end of the file.

```php
$this->filter->onSubmit(function (): void {
    $this->tui->setFocus($this->list);

    // Request the latest page of entries matching the search query.
    $this->requestPage(cursor: null, forward: false, query: $this->filter->getValue());
});
```

The search ignores case and covers the whole file. The log reader keeps one page of matches at a time. Use the same navigation keys to browse other pages of matches. Submit an empty query to see all entries again.

On large files, the log reader scans the file in small batches between key presses. With the list focused, Escape cancels a scan in progress. If no scan is running, **Escape quits the log reader**.

<video src="./log-reader-demo.mp4" width="100%" controls autoplay muted loop playsinline aria-label="Terminal recording of searching the sample log for the word “query”, viewing the matching entry and pressing q to quit.">
  <a href="./log-reader-demo.mp4">Terminal recording of searching the sample log for the word “query”, viewing the matching entry and pressing q to quit.</a>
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

    return null;
}
```

A scan is a PHP generator. After each batch, `tick()` checks whether it has spent five milliseconds on the scan. If so, it returns `true` to request another tick soon. TUI can process input and redraw the screen before the scan resumes.

Once the scan finishes, `tick()` returns `null`. TUI resumes idle polling, which means it calls `tick()` at a slower, regular interval even when you press no keys. This keeps the clock and file checks running. Returning `false` would disable those idle calls.

## Conclusion

The log reader runs inside a plain Console command. We used widgets and containers to lay out the screen, and key bindings, a global listener and focus to decide where key presses go. A tick callback keeps the log reader responsive while it scans the file.

Try the [demo repository](https://github.com/nozarashi20/log-reader-tui-demo) with your own logs, or read the [Symfony TUI documentation](https://symfony.com/doc/current/tui.html) to explore the other widgets.
