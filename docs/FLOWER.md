# Boulder

## Build and open

    ./run.sh

## The notch

Click the notch for sound, each app's volume, music, timer, calendar, files, screenshots and more. **Boulder AI** is the little face beside it, and the first tile in the sections grid. It opens Boulder's panel; the arrow at its top left goes back.

The notch widens while Boulder listens, talks or works, and knocks when something is done. Click a notice to go to it. A button in the panel moves it to the side and back; so do `/window`, `/top`, `/left` and `/right`.

## Calling Boulder

Off until you turn it on, with the ear button in the panel or in Settings, Talk and draw. Then say "Boulder, close this tab", in one go or after the pop sound. For 30 seconds after a request the name can be left out.

- The microphone stays on while it is switched on. Speech is recognized on your Mac; a request is handled only after the name.
- While it works or talks, a plain "stop", "never mind" or "that's enough" ends everything. A new request is done after it. If its own sentence contains the word, say it again a moment later.
- Not reacting? Settings, Talk and draw shows whether it listens and the last words it heard.
- "Boulder, voice mode" starts a conversation without the name; the button in the message box does too. "Stop" or "thank you" ends it.
- It rests while the screen is locked and after the panic key.
- Opening and closing tabs, and opening the apps and sites in the Apps tab, work without an AI. Everything else needs one that can see.
- Loud music makes it hard to hear you. Holding Control always works.

## Hold to talk

Hold **Control** or **Fn**, talk, and draw on the screen if you like. Let go:

- A question gets a lesson. Boulder talks, frames the parts on your screen and writes on a whiteboard at the side, where you can draw too.
- A task gets done, see below.

It needs Accessibility, Microphone, Speech Recognition and Screen Recording. One picture of the screen goes to the AI for each question. Key and voice are under Settings, Talk and draw.

**Voices**: "studio" ones come from Gemini and need its key. A free key covers about 10 replies a day, then the Mac's voice steps in; what is said goes to Google. "Natural" ones are free Premium voices that run on your Mac without a limit; get them with the button there.

## Going to places

"Go to …" and "open …" look in this order: places you taught it, the Apps tab, web addresses, open browser tabs, apps on your Mac, bookmarks, a button with that name, then a web search. All but the last need no AI and open at once. Bookmarks and tab titles are read on your Mac only.

To teach it a place, open the page and say "remember this page as home access center", or add it under Settings, Places.

## Boulder uses your Mac

Say it while holding the key, type `/do go to my home access center`, or ask in the chat and press the button. Boulder looks at the screen, clicks and types, step by step.

- **Esc** or the stop button in the notch stops it. It waits while you move the mouse.
- It asks first before things like sending, buying, submitting or deleting, and before every step in Terminal, System Settings and password managers.
- It does not type into password fields. Sign in yourself, then ask again.
- Steps that need looking send a picture of your screen, or with Groq only the names of its buttons, to the AI. Close what it should not see.
- It can misread a page or press the wrong thing, so watch it with anything important. Free AI plans may make it pause.
- To switch it off: Apps, Plugins, "Use my Mac".

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌥⌘S or ⌃⌥S | Show or hide Boulder (Esc also closes it) |
| ⌃⌥W | Watch the window in front; again to stop |
| ⌥⌘A | Annotate the screen |
| ⌃⌥⌘] / ⌃⌥⌘[ | Dim the screen more / less |
| ⌃⌥⌘= / ⌃⌥⌘- | Display brightness up / down |
| ⌃⌥⌘0 | Turn off all dimming |
| ⌃⌥⌘L | Lock the chat server |

Typed commands work in any message field: `/dim 40`, `/bright 80`, `/warm 20`,
`/panel 30`, `/clear`, `/do`, `/watch`, `/top`, `/left`, `/right`, `/hide`, `/annotate`, `/lock`, `/help`.

Brightness needs Display brightness switched on in Settings.

## Team server

1. Install [Tailscale](https://tailscale.com) and sign in. It gives your Mac an `https://` address.
2. In Boulder, open Messages, People, and press **Start** under "Start my own private server".
3. Build Boulder once more. From now on, copies built on your Mac know your server.
4. Under **Members**, press **Copy Boulder for a friend** and give them the zip. They open it once with System Settings, Privacy & Security, **Open Anyway**.
5. Your friend opens Messages and creates a username.
6. Press **Let in** when the name appears. Or press **Add friend** first and type the `@username` you agreed on; whoever signs up with it comes straight in.

Only copies built on your Mac can sign up this way. For anyone else, **Copy
invite link** makes a link that works once, for 24 hours. Your server's address
and sign-up key are put in the app, not in this repository, so give your copy
only to people you trust.

The server runs while Boulder is open and your Mac is awake. **Members** removes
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

## Boulder AI

- Works as soon as one AI is connected, with nothing to download. It uses the free ones first and shows which one answered. On macOS 26 with Apple Intelligence it works without a key.
- **Agents**: twelve built in, plus your own. Each can use its own AI.
- **Biochemical pathways** (Agents tab): fourteen pathways drawn step by step with enzymes, costs, control and a quiz. ATP counts follow the 2.5 per NADH convention.
- **Side chats**: the button at the top left of the chat lists agents and earlier chats, with search.
- **Notes**: write them, or press the note button under an answer. Summarize, Quiz me and Flashcards send that note to the AI.
- **Plugins** (Apps, Plugins): open apps, search websites, save notes, set reminders, change the screen mode, run your Shortcuts. The AI only offers a button; nothing happens until you press it.
- Corrections of answers that came from a company's AI stay out of training files.

## The desktop character

Point at it for its buttons, click it for a small chat, drag it anywhere.

- **Draft** keeps what you write until you send it. **Improve** rewrites it as a clearer prompt, and Copy takes it to another app.
- **Voice** listens until you pause, answers aloud and listens again. It uses My AI if you set one up, otherwise Boulder AI.
- **Watch** looks at a window every two seconds and tells you when its work is done, such as another AI's answer or a render. With "Let the AI check the picture" on, pictures of that window go to the AI named there, each time it goes quiet or every two minutes while it keeps moving. Otherwise nothing leaves your Mac. The window can be covered, but not minimized, and a browser tab needs its own window.
- It tells you when an answer or Boulder Code is ready while the panel is closed.

## Boulder Code

Choose a project folder, then say what to build or fix. It reads, searches, writes and edits files in that folder, and runs commands.

- **Ask first** waits for your yes on each change. **Plan only** looks and plans. **Auto-edit** changes files by itself. Commands always ask.
- It reads `BOULDER.md`, `CLAUDE.md` or `AGENTS.md` in the folder for your project's rules.
- Its file tools cannot leave the folder, and skip files that usually hold keys, such as `.env`. **A command you approve runs with your full rights and can reach outside the folder**, so read it first.
- "Undo" puts back the files it wrote. It does not undo what a command did.
- What it reads goes to the AI named under the message box.

## Encrypted messages

- Each member's Boulder makes a private key that stays in their keychain. Direct messages can be opened only by the two people in them.
- Channels share a key that the owner's Boulder makes and hands to each approved member. It changes when someone is removed. New members can read earlier channel messages, and get in once the owner's Boulder has been unlocked on Messages.
- The server refuses unencrypted messages and stores only locked text and pictures. It still sees usernames, channel names, who writes to whom, and when.
- The lock button in a chat shows a code. Read it to each other once; if it matches, nobody is in between. Boulder warns and stops sending if someone's key changes.
- Losing the key, for example with a new Mac, means older messages cannot be opened there.
- The server makes one backup a day in its `backups` folder and keeps seven. They hold the same locked text, and only this Mac user can open them. A deleted message can stay in a backup for up to seven days; erasing unencrypted messages removes the older backups at once.
- Messages from before encryption are marked "Not encrypted". The owner can erase them under **Members**.
- Everyone needs this version. Give friends a new copy with **Copy Boulder for a friend**.
- The encryption uses Apple's CryptoKit (Curve25519, HKDF, AES-GCM), but this design has not been checked by an outside expert.

## The window

Boulder opens as a dark window with a sidebar: new chat, search, projects, library, agents, Boulder Code, plugins, and more. Drag it by its top, resize it at the edges. Settings, Window and notch has the older places: the notch or a side of the screen.

A **project** keeps chats together and adds its instructions to every answer in them. Right-click a chat to move it.

## Hand control

The hand button in the top bar, or "Boulder, turn on hand control". Point to move the pointer, pinch to click, two fingers to scroll, hold a fist to stop. Swiping an open hand, thumb up and three fingers run requests you write yourself. The camera is off until you turn it on; pictures are looked at on this Mac and not kept.

## More AIs

Settings, Add more AIs takes any number of OpenAI-compatible services. Boulder AI asks them in turn (Groq, Gemini, the added ones, then Claude, GPT and Grok) and moves on when one is over its limit. With a Groq key, clicking around is faster: Boulder first reads the names on the page and takes a picture only when it has to.

## Screen tutor, mini bot and modes

- **Teach tab** or `/explain your question`: the same lesson without the key. Framing is the model's estimate and can be off.
- **Mini bot**: click the floating flower for a small chat you can type or speak into. Drag it to move it; turn it off in Settings.
- **Modes**: `/focus`, `/study`, `/night`, or the buttons under the panel. `/clear` turns dimming off.
- **Boulder AI**: free and on your Mac. Settings, Boulder chatbot, offers the small model trained for Boulder (press **Set up**) or any [Ollama](https://ollama.com) model (press **Download and use**).

The screen tutor is an original implementation inspired by the idea behind [Clicky](https://github.com/farzaa/clicky); no Clicky code is used.

## Your own AI

- **Teach it**: press the graduation cap under an answer from any AI, correct it and press Teach. Each tutor gets its last 4 corrections along with every question.
- **Train it**: Settings, Boulder chatbot, **Train** adds your corrections of Boulder AI and My AI to its training, on your Mac. See [FlowerModel](../FlowerModel/README.md).
- **Train another model**: Settings, Teach your AI, Export saves the corrections of Boulder AI and My AI as a `.jsonl` file for a fine-tuning tool.
- **Attach it**: import the trained model into Ollama with `ollama create` and enter its name under Boulder AI, or enter the address of an OpenAI-compatible server under My AI.

Check each provider's terms before training a model on answers from Claude, GPT or Gemini.

## Tools, notch tiles and direct messages

- **Tools tab**: calculator, unit converter, world clock and a screen light for video calls. Commands: `/calc`, `/convert`, `/clock`, `/light`.
- **Notch gallery**: Boulder's AI, tools and app shortcuts come after the built-in sections. App shortcuts open the app or its website; they do not read your accounts.
- **Direct messages**: every approved member of a team server appears as `@name`. Only the two of you can read those messages.

## Messages

- Everyone picks a unique `@username` when they join. Press the pencil, type `@username` and start chatting; `#name` makes a channel for everyone.
- **Panic**: ⌥⌘` hides everything of Boulder's at once and locks your messages. Press ⌥⌘S to come back.
- Update `flower_server.py` on the server before using usernames and previews.

## Speed, Groq and recording

- Answers appear while they are being written. **Fast answers** in Settings keeps them short and asks the model to think less.
- **Grok** is xAI's model and needs a paid key from console.x.ai.
- **Groq**, a different company, runs open models very fast. Get a key at console.groq.com and paste it in Settings. Its usual models cannot read screenshots.
- **Web search** (the globe) works with Claude, GPT and Gemini. It is slower and may use up limits sooner.
- **Record**: the round button at the top of the panel, `/record`, or the notch tile. It uses the app's own screen recorder.
- Earlier AI chats are saved on this Mac, unencrypted and without screenshots. The clock button opens or deletes them.
