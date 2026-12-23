# Flower Chatbot

Flower includes a small LoRA adapter trained for study and research conversations on top of [Qwen2.5-1.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct). It uses the [MLX 4-bit conversion](https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit). Qwen is licensed under Apache 2.0. The original model remains subject to its own license.

The adapter was trained on 51 original example conversations in `data/train.jsonl`, with 6 separate examples in `data/valid.jsonl`. At 50 iterations, validation loss was 2.232, down from 3.950 at initialization. This small dataset is a starting point and does not establish general accuracy or reliability. The base model supplies most of the chatbot's capabilities.

## Run locally

On an Apple silicon Mac, run the following from the project directory.

```sh
./FlowerModel/setup-local.sh
./build-flower.sh
```

Open `build/stage.noindex/Flower.app`, then choose **Flower** and **Flower model** in the API settings. The app starts the local model when you ask a question. The first request can take time while the model loads. The runtime and base weights are downloaded separately and are excluded from Git. The trained adapter is included in `adapters/`.

## Train another adapter

Replace the JSONL examples with conversations you have permission to use. Keep validation examples separate. The following command writes to a new directory.

```sh
./FlowerModel/runtime/bin/python -m mlx_lm.lora \\
  --model FlowerModel/models/base --train --data FlowerModel/data \\
  --adapter-path FlowerModel/adapters-experiment --iters 50 \\
  --batch-size 2 --num-layers 8 --learning-rate 1e-5 --mask-prompt
```

Evaluate outputs and held-out examples before replacing the included adapter. See the [MLX LM training guide](https://github.com/ml-explore/mlx-lm/blob/main/mlx_lm/LORA.md). The runtime, model downloads and training require disk space, memory and time. Avoid including private conversations without permission.
