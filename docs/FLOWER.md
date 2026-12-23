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
`/panel 30`, `/clear`, `/left`, `/right`, `/hide`, `/annotate`, `/lock`, `/snow`, `/lights`, `/help`.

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
- Messages between people are end-to-end encrypted, see below.
- A Discord webhook, if you set one, copies posts outside all of this.

## Encrypted messages

- Each member's Flower makes a private key that stays in their keychain. Direct messages can be opened only by the two people in them.
- Channels share a key that the owner's Flower makes and hands to each approved member. It changes when someone is removed. New members can read earlier channel messages, and get in once the owner's Flower has been unlocked on Messages.
- The server refuses unencrypted messages and stores only locked text and pictures. It still sees usernames, channel names, who writes to whom, and when.
- The lock button in a chat shows a code. Read it to each other once; if it matches, nobody is in between. Flower warns and stops sending if someone's key changes.
- Losing the key, for example with a new Mac, means older messages cannot be opened there.
- Messages from before encryption are marked "Not encrypted". The owner can erase them under **Members**.
- Everyone needs this version. Give friends a new copy with **Copy Flower for a friend**.
- The encryption uses Apple's CryptoKit (Curve25519, HKDF, AES-GCM), but this design has not been checked by an outside expert.

## Snow and lights

Snow falls inside the panel and lies along the bottom of the white area. Scroll or drag on it to roll a ball; the further it rolls, the bigger it gets. Drag one ball on top of another to make a snowman, and drag the lower one to move the whole snowman. Double-click melts a ball. The snowflake button, `/snow` and `/lights` switch it on and off. It is on by itself in December.

## Screen tutor, mini bot and modes

- **Teach tab** or `/explain your question`: takes one screenshot, sends it to the chosen model, lists the steps, frames the matching spot on screen and writes notes on the whiteboard. Framing is the model's estimate and can be off.
- **Mini bot**: click the floating flower for a small chat you can type or speak into. Drag it to move it; turn it off in Settings.
- **Modes**: `/focus`, `/study`, `/night`, or the buttons under the panel. `/clear` turns dimming off.
- **Flower AI**: free and on your Mac. Settings, Flower chatbot, offers the small model trained for Flower (press **Set up**) or any [Ollama](https://ollama.com) model (press **Download and use**).

The screen tutor is an original implementation inspired by the idea behind [Clicky](https://github.com/farzaa/clicky); no Clicky code is used.

## Your own AI

- **Teach it**: press the graduation cap under an answer from any AI, correct it and press Teach. Each tutor gets its last 4 corrections along with every question.
- **Train it**: Settings, Flower chatbot, **Train** adds your corrections of Flower AI and My AI to its training, on your Mac. See [FlowerModel](../FlowerModel/README.md).
- **Train another model**: Settings, Teach your AI, Export saves the corrections of Flower AI and My AI as a `.jsonl` file for a fine-tuning tool.
- **Attach it**: import the trained model into Ollama with `ollama create` and enter its name under Flower AI, or enter the address of an OpenAI-compatible server under My AI.

Check each provider's terms before training a model on answers from Claude, GPT or Gemini.

## Tools, notch tiles and direct messages

- **Tools tab**: calculator, unit converter, world clock and a screen light for video calls. Commands: `/calc`, `/convert`, `/clock`, `/light`.
- **Notch gallery**: Flower's AI, tools and app shortcuts come after the built-in sections. App shortcuts open the app or its website; they do not read your accounts.
- **Direct messages**: every approved member of a team server appears as `@name`. Only the two of you can read those messages.

## Messages

- Everyone picks a unique `@username` when they join. Press the pencil, type `@username` and start chatting; `#name` makes a channel for everyone.
- **Panic**: ⌥⌘` hides everything of Flower's at once and locks your messages. Press ⌥⌘S to come back.
- Update `flower_server.py` on the server before using usernames and previews.

## Speed, Groq and recording

- Answers appear while they are being written. **Fast answers** in Settings keeps them short and asks the model to think less.
- **Grok** is xAI's model and needs a paid key from console.x.ai.
- **Groq**, a different company, runs open models very fast. Get a key at console.groq.com and paste it in Settings. Its usual models cannot read screenshots.
- **Web search** (the globe) works with Claude, GPT and Gemini. It is slower and may use up limits sooner.
- **Record**: the round button at the top of the panel, `/record`, or the notch tile. It uses the app's own screen recorder.
- Earlier AI chats are saved on this Mac, unencrypted and without screenshots. The clock button opens or deletes them.
