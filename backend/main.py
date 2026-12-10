import os

import uvicorn
from fastapi import FastAPI
from prometheus_fastapi_instrumentator import Instrumentator

app = FastAPI(title="Lab1 API")

# Kích hoạt tính năng thu thập số liệu và mở cổng /metrics
Instrumentator().instrument(app).expose(app)

NOT_CONFIGURED = "Not Configured Yet"


@app.get("/")
def read_root():
    # DB_PASSWORD do Vault & External Secrets bơm vào Pod (Secret backend-env-secret)
    db_password = os.getenv("DB_PASSWORD", NOT_CONFIGURED)
    configured = bool(db_password) and db_password != NOT_CONFIGURED
    return {
        "message": "Hello from FastAPI Backend!",
        "db_status": "Connected" if configured else "Missing Secret",
        "secret_length": len(db_password) if configured else 0,
    }


@app.get("/health")
def health():
    # Dùng cho liveness/readiness probe của Kubernetes
    return {"status": "ok"}


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=int(os.getenv("PORT", "8000")))
