# Flower

Flower is a macOS utility and study workspace based on [Flower](https://github.com/Axhil43/Flower), which derives from [Vorssaint](https://github.com/vorssaint/vorssaint-utils). This build adds the Flower Chatbot, a compact prompt panel, a side whiteboard and a Matrix private-chat client.

## Open the app

On Apple silicon with the macOS command-line developer tools installed, run `./build-flower.sh` from this directory. The local bundle is written to `build/stage.noindex/Flower.app`. Open it in Finder. The build does not install into Applications or require a developer certificate. The local bundle is ad-hoc signed.

Flower appears in the menu bar and opens its side chat on first launch. Use Control–Option–S to toggle the side hub, Control–Option–F for the small assistant, or Option–Command–A to annotate the screen. Option–Command–S also toggles the side hub. Right-click the notch for Flower actions. The Dynamic Island can be enabled in the Features hub if it is off. The side hub has edge placement, panel and screen dimming, warmth, focus/study/night presets, and a haptics setting.

## Models and conversations

The Flower provider can run the included study LoRA adapter on a local Qwen model, or use Apple Intelligence when available on macOS 26 or later. Run `./FlowerModel/setup-local.sh` to install the optional runtime and download the base model, then choose Flower model in API settings. For another local model, enter its chat-completions endpoint and model name. Personal instructions and reference material are added to prompts. See [FlowerModel/README.md](FlowerModel/README.md) for training details.

Claude, GPT and Gemini use provider API keys entered in the API tab. Selecting a cloud provider and pressing Ask sends the prompt and any attached screenshot to that provider. Local Flower can extract text from an annotated screenshot using Vision. Chat history, including attached screenshots, is saved in `~/Library/Application Support/Flower/chat-history.json`. Use the trash button in Messages to clear a provider's history.

## Private chat

The Private tab connects to a Matrix homeserver you choose. An administrator must provide accounts and invite access to private rooms. The app can create invite-only rooms and direct conversations, accept invitations, and send text messages. Lock ends the current session. The server itself must be provisioned separately. This client does not support end-to-end encrypted rooms and will not send messages to them. The original Server tab remains a local archive, with an optional Discord bridge that sends messages when configured.

## Sources and limitations

- Flower and Vorssaint are GPL-3.0-or-later. Their existing copyright notices and license are retained.
- [Clicky](https://github.com/farzaa/clicky) is an MIT-licensed reference for the screen-teaching experience. Flower's annotation and side panel build on the existing Flower implementation.
- The available Flowbar ZIP contained a compiled 3.4.5 app. Editable Flowbar 3.4.6 source was not available, so its internals could not be merged or matched feature for feature.
- Existing app shortcuts open installed apps or websites. They do not provide full third-party account synchronization.
- Screen capture, accessibility and other macOS features may ask for permission when used. Ad-hoc builds can require permissions again after rebuilding.
- The local app is not notarized or published. Upstream self-updates are disabled in the Flower build.
