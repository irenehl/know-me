from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Service configuration loaded from environment variables."""

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "know-me-extraction"
    host: str = Field(default="0.0.0.0", validation_alias="EXTRACTION_HOST")
    port: int = Field(default=8000, validation_alias="EXTRACTION_PORT")
    database_url: str | None = Field(default=None, validation_alias="DATABASE_URL")
    redis_url: str | None = Field(default=None, validation_alias="REDIS_URL")
    worker_enabled: bool = Field(default=False, validation_alias="EXTRACTION_WORKER_ENABLED")


settings = Settings()
