# syntax=docker/dockerfile:1
FROM runpod/base:3.1.1-cuda1300-ubuntu2404

WORKDIR /ComfyUI

RUN pip install --no-cache-dir torch==2.11.0 torchvision==0.26.0 torchaudio==2.11.0 --index-url https://download.pytorch.org/whl/cu130

COPY . .

RUN ./mauro-files/install-custom-nodes.sh

RUN ./mauro-files/install-pip-requirements.sh

RUN python -c "import torch; assert torch.version.cuda == '13.0', torch.__version__"
