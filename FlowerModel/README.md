# Boulder Chatbot

Boulder includes a small LoRA adapter trained for study and research conversations on top of [Qwen2.5-1.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct). It uses the [MLX 4-bit conversion](https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit). Qwen is licensed under Apache 2.0. The original model remains subject to its own license.

The adapter was trained on 51 original example conversations in `data/train.jsonl`, with 6 separate examples in `data/valid.jsonl`. At 50 iterations, validation loss was 2.232, down from 3.950 at initialization. This small dataset is a starting point and does not establish general accuracy or reliability. The base model supplies most of the chatbot's capabilities.

## Use it

In Boulder, open Settings and press **Set up** under "Boulder chatbot". It needs
an Apple silicon Mac, about 5 GB of free space while installing, and a few
minutes. Everything goes into `~/Library/Application Support/Flower/FlowerModel`.

## Train it again

Correct answers with the graduation cap in Boulder's chat, then press **Train**
in Settings. Training starts from the base model each time and uses
`data/train.jsonl` plus your corrections, for 200 steps. The result is stored
next to the original adapter, and **Undo training** goes back to that one.

Avoid private conversations in training data. Check a provider's terms before
training on answers from its models; Boulder leaves those out by itself.
