import os

# The /api/v1 endpoints require BACKEND_API_KEY. Provide a test-only value
# before app.config is imported so the suite runs without a real .env key.
os.environ.setdefault("BACKEND_API_KEY", "test-backend-api-key")
