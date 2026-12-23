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
- **Mini bot**: click the floating flower for a small chat you can type or speak into. Drag it to move it; turn it off in Settings.
- **Modes**: `/focus`, `/study`, `/night`, or the buttons under the panel. `/clear` turns dimming off.
- **Flower AI**: free local model through [Ollama](https://ollama.com). Install it, run `ollama pull gemma3`, then turn it on in Settings.

The screen tutor is an original implementation inspired by the idea behind [Clicky](https://github.com/farzaa/clicky); no Clicky code is used.

## Your own AI

- **Teach it**: press the graduation cap under an answer from Flower AI or My AI, correct the answer and press Teach. The last 6 corrections are sent along with every question.
- **Train it**: Settings, Teach your AI, Export saves every correction as a `.jsonl` file for a fine-tuning tool.
- **Attach it**: import the trained model into Ollama with `ollama create` and enter its name under Flower AI, or enter the address of an OpenAI-compatible server under My AI.

Only your own models can be taught this way. Check each provider's terms before training a model on answers from Claude, GPT or Gemini.

## Tools, notch tiles and direct messages

- **Tools tab**: calculator, unit converter, world clock and a screen light for video calls. Commands: `/calc`, `/convert`, `/clock`, `/light`.
- **Notch gallery**: Flower's AI, tools and app shortcuts come after the built-in sections. App shortcuts open the app or its website; they do not read your accounts.
- **Direct messages**: every approved member of a team server appears as `@name`. Only the two of you can read those messages in the app, but whoever runs the server can read its database. Update `flower_server.py` on the server first.
