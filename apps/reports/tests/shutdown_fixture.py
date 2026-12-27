import asyncio
import os
from pathlib import Path

from app.main import create_app

app = create_app()


@app.get("/test/in-flight")
async def in_flight():
    Path(os.environ["REPORTS_STARTED_FILE"]).touch()
    await asyncio.sleep(2)
    return {"status": "finished"}
