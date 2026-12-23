# Flower side panel

## Build and open

    ./build.sh --dev --install
    open -a /Applications/Flower.app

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

1. Install [Tailscale](https://tailscale.com) and sign in. It gives your Mac an `https://` address.
2. In Flower, open Messages, People, and press **Start** under "Start my own private server".
3. Build Flower once more. From now on, copies built on your Mac know your server.
4. Under **Members**, press **Copy Flower for a friend** and give them the zip. They open it once with System Settings, Privacy & Security, **Open Anyway**.
5. Your friend opens Messages and creates a username.
6. Press **Let in** when the name appears. Or press **Add friend** first and type the `@username` you agreed on; whoever signs up with it comes straight in.

Only copies built on your Mac can sign up this way. For anyone else, **Copy
invite link** makes a link that works once, for 24 hours. Your server's address
and sign-up key are put in the app, not in this repository, so give your copy
only to people you trust.

The server runs while Flower is open and your Mac is awake. **Members** removes
people. The address is reachable from the internet, but a stranger gets nothing
without an invite and your approval.

To run it without the app, use `Server/start-server.sh`, and `invite`,
`members`, `approve USERNAME` and `revoke USERNAME` of `Server/flower_server.py`.

## What the lock covers

- Notes under "My notes" are encrypted on disk; the key is in your keychain.
- Opening the Messages tab needs Touch ID or the Mac password. It locks on sleep,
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

- **Teach it**: press the graduation cap under an answer from any AI, correct it and press Teach. Each tutor gets its last 4 corrections along with every question.
- **Train it**: Settings, Teach your AI, Export saves the corrections of Flower AI and My AI as a `.jsonl` file for a fine-tuning tool.
- **Attach it**: import the trained model into Ollama with `ollama create` and enter its name under Flower AI, or enter the address of an OpenAI-compatible server under My AI.

Check each provider's terms before training a model on answers from Claude, GPT or Gemini.

## Tools, notch tiles and direct messages

- **Tools tab**: calculator, unit converter, world clock and a screen light for video calls. Commands: `/calc`, `/convert`, `/clock`, `/light`.
- **Notch gallery**: Flower's AI, tools and app shortcuts come after the built-in sections. App shortcuts open the app or its website; they do not read your accounts.
- **Direct messages**: every approved member of a team server appears as `@name`. Only the two of you can read those messages in the app, but whoever runs the server can read its database. Update `flower_server.py` on the server first.

## Messages

- Everyone picks a unique `@username` when they join. Press the pencil, type `@username` and start chatting; `#name` makes a channel for everyone.
- **Panic**: ⌥⌘` hides everything of Flower's at once and locks your messages. Press ⌥⌘S to come back.
- Update `flower_server.py` on the server before using usernames and previews.

## Speed, Groq and recording

- Answers appear while they are being written. **Fast answers** in Settings keeps them short and asks the model to think less.
- **Groq** runs open models very fast. Get a key at console.groq.com and paste it in Settings. Its usual models cannot read screenshots.
- **Web search** (the globe) works with Claude, GPT and Gemini. It is slower and may use up limits sooner.
- **Record**: the round button at the top of the panel, `/record`, or the notch tile. It uses the app's own screen recorder.
- Earlier AI chats are saved on this Mac, unencrypted and without screenshots. The clock button opens or deletes them.
