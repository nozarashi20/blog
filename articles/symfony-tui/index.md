# Build interactive terminal interfaces with Symfony TUI

Fabien Potencier introduced the component at [SymfonyLive Paris 2026](https://live.symfony.com/2026-paris/schedule/keynote). Symfony TUI lets you build interactive terminal interfaces from PHP widgets. You arrange the widgets and decide what the keys do. TUI reads the input and redraws the screen.

Ideally, you'd centralize your application logs with Loki and Grafana, the ELK stack, or a similar setup. If you can access the logs but can't use the web interface, a small terminal tool gives you a way to browse and search them. We'll start with a small Console command, then walk through a reader that uses a local log file.

Symfony Console already lets you format output with `SymfonyStyle`, prompt for a choice with `ChoiceQuestion`, and report progress with `ProgressBar`. Our log reader needs a screen that stays open while you search and browse. With TUI, the list and search field stay visible as you switch between typing a query and navigating the results.

## Install Symfony TUI

The examples use Symfony TUI 8.2.

```sh
composer require symfony/tui
```

TUI is experimental, so its API can change in a minor release. The [demo project](https://github.com/nozarashi20/log-reader-tui-demo) requires PHP 8.5 or later.

## Create and run a TUI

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

![Terminal recording of launching the first TUI, displaying the welcome message, and pressing q to return to the shell.](./log-reader-session.gif)

## Run the log reader

The demo repository contains the complete reader. The Console command checks the file path and starts TUI. `LogBrowser` builds the screen and connects the widgets to the file reader. [Console command](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Command/ReadLogCommand.php) · [`LogBrowser`](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Tui/LogBrowser.php)

From the demo project's directory, install its dependencies and run the reader on the sample log.

```sh
composer install
php bin/console app:read-log samples/demo.log
```

Without a file argument, the command reads the current environment's log. In development, that is usually `var/log/dev.log`.

## Browse entries and open details

`LogBrowser` creates a search field and a list.

```php
$this->filter = new InputWidget()->setPrompt('Search file: ');
$this->list = new SelectListWidget([], maxVisible: 8)->expandVertically(true);
```

The list widget handles selection and scrolling. It shows up to eight entries at once, depending on the space in the terminal. The reader opens at the newest entry. Up moves to the previous entry and Down to the next. Within a page, Left moves the selection just above the visible entries and Right moves it just below.

Press Enter on an entry to see its details. Use Up and Down to scroll the text, then press Escape to return to the same entry. The reader shows malformed records as plain text and marks entries over 64 KiB as truncated.

The demo escapes control characters before displaying log text in the terminal. [Log entry formatter](https://github.com/nozarashi20/log-reader-tui-demo/blob/main/src/Log/LogEntry.php)

![Terminal recording of scrolling through the sample log, opening a payment error with Enter, and returning to the list with Escape.](./log-reader-navigation.gif)

## Move between log pages

Each page holds up to 500 entries, with a 256 KiB limit on retained log data. `LogReader` reads the file in blocks and uses byte offsets to find the adjacent pages. At the first entry of a page, press Left again to load the older page. At the last entry, press Right again to load the newer page. End returns to the latest page.

When a page loads, `setItems()` replaces the list and selects the first entry. When you move to an older page, the browser selects its last entry so you can keep scrolling from where you left off.

The sample log has 12 entries. To reproduce the recording, start with an empty development log and run these commands. The generator appends to `var/log/dev.log`.

```sh
php bin/console app:generate-logs --count=2500
php bin/console app:read-log
```

The recording opens on the newest page. It crosses three page boundaries with Left, then crosses the same three with Right. The cuts skip repeated presses within a page. Watch the selection counter change from `1/500` to `500/500` when an older page loads, and from `500/500` to `1/500` when a newer one loads. After the third move to an older page, the selection is already at the bottom, so the first Right press loads the next page immediately.

![Terminal recording of moving three log pages back with Left and three pages forward with Right.](./log-reader-pagination.gif)

## Share keys between widgets

The browser puts the input and list in a vertical container so the query stays visible while you browse. Focus tells TUI which widget receives keyboard input. The browser sets focus to the list when it attaches the container.

```php
$this->tui->add($this->browser)->setFocus($this->list);
$this->tui->addListener($this->handleInput(...));
$this->tui->onTick($this->tick(...));
```

TUI calls the global listener before it passes a key to the focused widget. Press `/` while browsing to focus the search field. The listener calls `stopPropagation()` so the slash doesn't also become the first character of the query. While the field has focus, typing `q` adds it to the search text. In the list, `q` quits. Ctrl-C quits from any view.

## Search the whole file

`InputWidget` handles text editing. When you press Enter, the submission handler returns focus to the list and requests the latest page of matches.

```php
$this->filter->onSubmit(function (): void {
	$this->tui->setFocus($this->list);
	$this->requestPage(null, false, $this->filter->getValue());
});
```

The search covers the whole file, including entries outside the current page, and ignores case. The reader keeps one page of matches at a time. Use the same navigation keys to reach older or newer matches. Press Escape to cancel a scan in progress. Submit an empty query to return to the unfiltered log.

## Update the screen while idle

`onTick()` gives the reader a chance to work between key presses. In `LogBrowser::tick()`, the reader updates the session timer when the number of elapsed seconds changes.

```php
$seconds = (int) ((hrtime(true) - $this->startedAt) / 1_000_000_000);
if ($seconds !== $this->seconds) {
	$this->seconds = $seconds;
	$this->renderStatus();
	if ($this->scan === null && $this->isFollowing()) {
		$this->refreshLatest();
	}
}
```

While the unfiltered list has focus and its newest entry is selected, the reader also checks the file once a second. If the file changes, the reader reloads the latest page. Move off the newest entry to browse without following new arrivals.

The same callback processes file scans in short batches so the interface can keep handling input. It returns `true` to request another tick while a scan is in progress and `null` to use TUI's idle polling interval after the scan finishes.

![Terminal recording of searching the sample log for query, watching the session timer advance with the match on screen, and quitting with q.](./log-reader-demo.gif)

## Conclusion

I hope this log reader gave you a feel for how Symfony TUI fits into a Console command. We used widgets to display and search the log, focus to decide where keystrokes go, and a tick callback to keep the reader responsive while it scans the file.

That's only part of what Symfony TUI can do. You can try the complete reader with your own logs or explore the other widgets in the documentation. [Demo repository](https://github.com/nozarashi20/log-reader-tui-demo) · [Symfony TUI documentation](https://symfony.com/doc/current/tui.html)
