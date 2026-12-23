# Flower side panel

## Build and open

    ./build.sh --dev
    open "build/stage.noindex/Vorssaint (Developer).app"

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌥⌘S | Show or hide the panel (Esc also closes it) |
| ⌥⌘A | Annotate the screen |
| ⌃⌥⌘] / ⌃⌥⌘[ | Dim the screen more / less |
| ⌃⌥⌘= / ⌃⌥⌘- | Display brightness up / down |
| ⌃⌥⌘0 | Turn off all dimming |
| ⌃⌥⌘L | Lock the chat server |

Typed commands work in any message field: `/dim 40`, `/bright 80`, `/warm 20`,
`/panel 30`, `/clear`, `/left`, `/right`, `/hide`, `/annotate`, `/lock`, `/help`.

Brightness needs Display brightness switched on in Settings.

## Team server

On the computer that hosts it (yours, as the developer):

    python3 Server/flower_server.py serve      # leave running
    python3 Server/flower_server.py invite     # one code per person, 24 hours
    python3 Server/flower_server.py members    # see who asked
    python3 Server/flower_server.py approve ID
    python3 Server/flower_server.py revoke ID

On the same Mac, the app's Team server address is `http://127.0.0.1:8787`.
Other people need an `https://` address: put the server behind an HTTPS proxy or
tunnel, or start it with `--host 0.0.0.0 --cert cert.pem --key key.pem` using a
certificate their Macs trust.

## What the lock covers

- Notes under "This Mac" are encrypted on disk; the key is in your keychain.
- Opening the Team tab needs Touch ID or the Mac password. It locks on sleep,
  screen lock, ⌃⌥⌘L, or five minutes after the panel closes.
- The team server answers only approved members. Its database is not encrypted,
  so whoever controls the host computer can read it.
- A Discord webhook, if you set one, copies posts outside all of this.

## Screen tutor, mini bot and modes

- **Teach tab** or `/explain your question`: takes one screenshot, sends it to the chosen model, lists the steps, frames the matching spot on screen and writes notes on the whiteboard. Framing is the model's estimate and can be off.
- **Mini bot**: the round floating button opens the Teach tab. Drag it to move it; turn it off in Settings.
- **Modes**: `/focus`, `/study`, `/night`, or the buttons under the panel. `/clear` turns dimming off.
- **Flower AI**: free local model through [Ollama](https://ollama.com). Install it, run `ollama pull gemma3`, then turn it on in Settings.

The screen tutor is an original implementation inspired by the idea behind [Clicky](https://github.com/farzaa/clicky); no Clicky code is used.
