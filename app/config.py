from typing import Optional

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings loaded from environment variables or .env."""

    database_url: str = "sqlite:///./feline_health.db"
    dev_device_api_key: str = "dev-litter-box-001a-secret-key"
    alert_webhook_url: Optional[str] = None

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()
