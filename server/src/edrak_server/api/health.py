from fastapi import APIRouter, Request

router = APIRouter()


@router.get("/health")
async def health(request: Request) -> dict:
    """Server state, and for each AI slot whether a real model or a stand-in fills it."""
    return {"status": "ok", "slots": request.app.state.slots.kinds()}
