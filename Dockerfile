# FBEXAI-AD container: Linux + Python + PyTorch (CUDA 12.1) + ANTs + all dependencies.
# Runs on the user's own computer; ADNI data are mounted read-only and never copied into the image.
FROM pytorch/pytorch:2.3.1-cuda12.1-cudnn8-runtime
ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1 TEMPLATEFLOW_HOME=/app/cache/templateflow
WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt antspyx nilearn templateflow
COPY . .
ENTRYPOINT ["python", "run_all.py"]
