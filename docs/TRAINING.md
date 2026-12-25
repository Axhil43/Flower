# Train your own tutor

The short way is in the app: Settings, Boulder chatbot, Set up, then Train. The steps below are for training a different or larger model.

You adapt a small open model with examples, then run it in Ollama. The notebook does the training on Google's computers, not on your Mac. Nobody has run these exact steps end to end for Boulder yet, so expect to adjust something.

## 1. Get the data

    cd Training
    python3 prepare_data.py

This downloads 2,262 tutoring conversations by real teachers (MathDial, middle school math) and writes `flower_tutor.jsonl`.

Better still, add your own. In Boulder, press the graduation cap under answers from Boulder AI and correct them. Export them in Settings, then:

    python3 prepare_data.py ~/Downloads/flower-training.jsonl

Do not add answers from Claude, GPT or Gemini without checking that their terms allow it. Leave out names and private messages.

## 2. Train

1. Open Unsloth's Llama 3.2 (1B and 3B) Conversational notebook, linked from https://unsloth.ai/docs/basics/inference-and-deployment/saving-to-ollama
2. Choose Runtime, Change runtime type, and a GPU.
3. Upload `flower_tutor.jsonl` with the folder button on the left.
4. In the data cell, replace the `load_dataset(...)` line with:

       dataset = load_dataset("json", data_files="flower_tutor.jsonl", split="train")

5. Run the cells from top to bottom. In the GGUF part, turn on one option only, `q4_k_m`, and download the `.gguf` file.

## 3. Use it in Boulder

Put the `.gguf` file in a folder with a text file called `Modelfile` holding the one the notebook printed, with its FROM line pointing to your file. Then:

    ollama create flower-tutor -f Modelfile

In Boulder's Settings, turn on "Use a local model" and enter `flower-tutor`.

## 4. Check it

Ask it ten questions you know the answers to and compare it with Gemini. A small model trained on math tutoring gets a tutor's manner, not more knowledge, and it will make mistakes.
