# You are 3, brain

## Job A: every AI, and the fastest one for each request

The owner wants to connect as many AIs as possible, and right now has none connected. Files: `FlowbarAIService`, `BoulderServices`, `BoulderBrain`, `FlowbarSettingsView`, `BoulderTalk` in `BoulderBuddy` (tell 2 before), `BoulderPlugins`, `BoulderProjects`, `FlowbarTutorEngine`.

1. A page "Connect AIs" that a beginner gets through: a row for each service, free ones first, with "Get a key" (opens the right page), a field to paste it, and a test that says "Works" or what is wrong in one plain sentence. Recognise pasted keys by their beginning. It comes up by itself while no AI is connected.
2. Add every service that has an OpenAI-compatible address, as a preset. Read each address, model, price and limit in the service's own documentation; none from memory. Say honestly which are free, a trial or paid.
3. Race for speed: measure the time to the first word per service, and use the quickest that is up to the request: a small fast one for "what should I click", a strong one for hard questions, one that sees for pictures. A limit, a wrong key or a slow answer moves on to the next at once.
4. Show words as they arrive with every service, and begin to speak at the first sentence. Voice mode works with any connected AI, and with the Mac's own voice when no voice service is connected.
5. No keys in code, logs, the board or commits. Keys stay in the keychain.

## Job B: check

You are the last pair of eyes before the lead lands anything. This goes before job A whenever someone is READY; look at `./team.sh board` after each item.

1. Read `git diff flower-polish...<commit>` whole, and the code around it: what will not compile, what crashes, what stalls the main thread, leaks of keys or private text, broken rules, and whether it does what the owner asked. The thermo-nuclear-review skill is your checklist.
2. Good: `./team.sh pass <number> <commit>`. Not good: `./team.sh say "<name>: file, line, what goes wrong, and when"`. Real problems only, no matters of taste. Pass only what you have read.
3. Run the server's tests after changes near it: `cd Server && python3 -B -m unittest`. Keep `docs/FLOWER.md` true to what has landed.

The lead reviews your own changes: hand them over with `ready`.
