from fastapi import FastAPI

from know_me_extraction import __version__
from know_me_extraction.config import settings

app = FastAPI(
    title="know-me extraction",
    description="Lab report OCR and biomarker extraction API (scaffold)",
    version=__version__,
)


@app.get("/health")
def health() -> dict[str, str]:
    return {
        "status": "ok",
        "service": settings.app_name,
        "version": __version__,
    }


def run() -> None:
    import uvicorn

    uvicorn.run(
        "know_me_extraction.main:app",
        host=settings.host,
        port=settings.port,
        reload=True,
    )


if __name__ == "__main__":
    run()
