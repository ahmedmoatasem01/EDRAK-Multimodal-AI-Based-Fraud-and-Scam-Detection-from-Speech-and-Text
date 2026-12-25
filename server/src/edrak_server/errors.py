"""The one shape of every error (Appendix C). It never repeats what was sent."""

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from starlette.exceptions import HTTPException
from starlette.responses import JSONResponse


class ApiError(Exception):
    """An answer that is not a success. [code] is a fixed word of the code."""

    def __init__(self, status: int, code: str, *, retry_after_s: int = 0) -> None:
        super().__init__(code)
        self.status = status
        self.code = code
        self.retry_after_s = retry_after_s


_BY_STATUS = {
    400: "bad_request",
    401: "signed_out",
    403: "not_allowed",
    404: "not_found",
    405: "bad_request",
    408: "too_slow",
    413: "too_large",
    422: "bad_request",
    429: "slow_down",
}


def error_answer(status: int, code: str | None = None, *, retry_after_s: int = 0) -> JSONResponse:
    code = code or _BY_STATUS.get(status, "server_error" if status >= 500 else "bad_request")
    headers = {"Retry-After": str(retry_after_s)} if retry_after_s else None
    return JSONResponse({"error": {"code": code, "retry_after_s": retry_after_s}}, status, headers)


def add_errors(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def ours(_: Request, error: ApiError) -> JSONResponse:
        return error_answer(error.status, error.code, retry_after_s=error.retry_after_s)

    @app.exception_handler(RequestValidationError)
    async def not_valid(_: Request, error: RequestValidationError) -> JSONResponse:
        # The error of the package holds the whole input.
        return error_answer(422)

    @app.exception_handler(HTTPException)
    async def of_the_framework(_: Request, error: HTTPException) -> JSONResponse:
        return error_answer(error.status_code)
