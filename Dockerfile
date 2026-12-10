FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Cài thư viện trước để tận dụng cache của Docker layer
COPY backend/requirements.txt ./backend/requirements.txt
COPY frontend/requirements.txt ./frontend/requirements.txt
RUN pip install --no-cache-dir -r backend/requirements.txt -r frontend/requirements.txt

# Copy mã nguồn của cả backend và frontend
COPY backend/ ./backend/
COPY frontend/ ./frontend/

# Script khởi chạy cả 2 dịch vụ khi chạy container độc lập (docker run).
# Trên Kubernetes, mỗi Deployment ghi đè `command` để chỉ chạy 1 dịch vụ.
RUN printf '%s\n' \
    '#!/bin/sh' \
    'set -e' \
    'cd /app/backend && uvicorn main:app --host 0.0.0.0 --port 8000 &' \
    'cd /app/frontend && exec streamlit run app.py --server.port=8501 --server.address=0.0.0.0' \
    > /app/start.sh && chmod +x /app/start.sh

# Chạy bằng user không phải root
RUN useradd --create-home --uid 10001 appuser && chown -R appuser /app
USER 10001

EXPOSE 8000 8501

CMD ["/app/start.sh"]
