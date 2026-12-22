#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["aiohttp>=3.10"]
# ///
"""Forward localhost requests to Hawk's middleman gateway, replacing the client's decoy API key
with a fresh Hawk access token. Each SDK already sends its key in the header middleman expects
for that path, so the proxy only swaps the value."""

import argparse
import asyncio
import json
import os
import sys
import time
from collections.abc import AsyncIterator, Mapping
from dataclasses import dataclass, field
from typing import Protocol, final

from aiohttp import ClientResponse, ClientSession, ClientTimeout, StreamReader, web

# How each auth header carries a token; a client's decoy value is replaced in this format.
AUTH_FORMATS = {"authorization": "Bearer {}", "x-api-key": "{}", "x-goog-api-key": "{}"}
HOP_BY_HOP = {"host", "content-length", "transfer-encoding", "connection", "content-encoding"}
MESSAGES_PATHS = ("/v1/messages", "/v1/messages/count_tokens")
BINDING_BETA = "thinking-binding-controls-2026-08-01"
# Anthropic takes requests of up to 32 MB; aiohttp's own limit for a body read whole is 1 MiB.
MAX_BODY = 64 * 1024**2
SESSION = web.AppKey("session", ClientSession)


class TokenSource(Protocol):
    async def get(self) -> str: ...


@final
@dataclass
class CachedCommandToken:
    """A token printed by a command, minted again once it is older than `ttl` seconds."""

    command: list[str]
    ttl: float
    _value: str = field(default="", init=False, repr=False)
    _minted: float = field(default=float("-inf"), init=False, repr=False)
    _lock: asyncio.Lock = field(default_factory=asyncio.Lock, init=False, repr=False)

    async def get(self) -> str:
        async with self._lock:
            if time.time() - self._minted > self.ttl:
                self._value, self._minted = await self._mint(), time.time()
            return self._value

    async def _mint(self) -> str:
        # Drop the script's own venv so `uv run --project` uses the project's.
        env = {k: v for k, v in os.environ.items() if k != "VIRTUAL_ENV"}
        proc = await asyncio.create_subprocess_exec(*self.command, stdout=asyncio.subprocess.PIPE, env=env)
        out, _ = await proc.communicate()
        if proc.returncode:
            raise web.HTTPBadGateway(text="minting a Hawk token failed (see the proxy's log; `hawk login`?)\n")
        return out.decode().strip()


def is_local_client(req: web.Request, port: int) -> bool:
    """Refuse what a web page could send: a foreign Host (DNS rebinding), a CORS preflight, or a
    request without any auth header (only a preflighted request can carry one cross-origin)."""
    has_auth = any(k.lower() in AUTH_FORMATS for k in req.headers)
    return req.host in {f"127.0.0.1:{port}", f"localhost:{port}"} and req.method != "OPTIONS" and has_auth


def peer_uid(peer_port: int, port: int) -> int | None:
    """Owner of the client end of the loopback connection 127.0.0.1:`peer_port` -> 127.0.0.1:`port`
    (Linux only). /proc/net/tcp shows each address as little-endian hex and the uid in field 7. Match
    both ends: a closed connection from the same port to elsewhere stays listed with uid 0."""
    want = [f"0100007F:{peer_port:04X}", f"0100007F:{port:04X}"]
    with open("/proc/net/tcp") as f:
        next(f)  # header
        for line in f:
            row = line.split()
            if row[1:3] == want:
                return int(row[7])
    return None


def swap_auth(name: str, value: str, token: str) -> str:
    fmt = AUTH_FORMATS.get(name.lower())
    return value if fmt is None else fmt.format(token)


def upstream_headers(headers: Mapping[str, str], token: str) -> dict[str, str]:
    return {k: swap_auth(k, v, token) for k, v in headers.items() if k.lower() not in HOP_BY_HOP}


def drop_mismatched_thinking(body: bytes) -> bytes | None:
    """The body asking Anthropic to drop a thinking block whose history changed, or None to forward it
    as it is. Delta compacts a thread and changes its tools but replays the old blocks, which Claude 5.6
    refuses with a 400 on every retry. Only adaptive thinking takes the field."""
    try:
        payload = json.loads(body)
    except ValueError:
        return None  # not ours to judge: the gateway answers a malformed body
    thinking = payload.get("thinking") if isinstance(payload, dict) else None
    if not isinstance(thinking, dict) or thinking.get("type") != "adaptive" or "block_binding" in thinking:
        return None
    thinking["block_binding"] = {"prefix_mismatch_behavior": "drop_block"}
    return json.dumps(payload).encode()


def add_beta(headers: dict[str, str]) -> dict[str, str]:
    name = next((k for k in headers if k.lower() == "anthropic-beta"), "anthropic-beta")
    betas = [b.strip() for b in headers.get(name, "").split(",") if b.strip()]
    return {**headers, name: ",".join(dict.fromkeys([*betas, BINDING_BETA]))}


def downstream_headers(headers: Mapping[str, str]) -> dict[str, str]:
    return {k: v for k, v in headers.items() if k.lower() not in HOP_BY_HOP}


async def relay(up: ClientResponse, req: web.Request) -> web.StreamResponse:
    """Send the upstream response back chunk by chunk, so streaming (SSE) arrives as it is made."""
    resp = web.StreamResponse(status=up.status, headers=downstream_headers(up.headers))
    await resp.prepare(req)
    async for chunk in up.content.iter_any():
        await resp.write(chunk)
    return resp


@final
@dataclass(frozen=True)
class Forwarder:
    upstream: str
    tokens: TokenSource
    port: int

    async def __call__(self, req: web.Request) -> web.StreamResponse:
        if not is_local_client(req, self.port):
            raise web.HTTPForbidden(text="send any decoy API key to 127.0.0.1\n")
        # Linux machines here have other users (sre, ssm-user): any local user can open a loopback
        # port, and the proxy would hand them this user's token. Serve only the proxy's own user.
        if sys.platform == "linux":
            peer = req.transport.get_extra_info("peername") if req.transport else None
            if peer is None or peer_uid(peer[1], self.port) != os.getuid():
                raise web.HTTPForbidden(text="this proxy serves only its own user\n")
        headers = upstream_headers(req.headers, await self.tokens.get())
        data: StreamReader | bytes = req.content
        if req.method == "POST" and req.path.endswith(MESSAGES_PATHS):
            data = await req.read()
            if (rewritten := drop_mismatched_thinking(data)) is not None:
                data, headers = rewritten, add_beta(headers)
        async with req.app[SESSION].request(
            req.method, self.upstream + req.path_qs, headers=headers, data=data, allow_redirects=False
        ) as up:
            return await relay(up, req)


async def client_session(app: web.Application) -> AsyncIterator[None]:
    async with ClientSession(timeout=ClientTimeout(total=None)) as session:
        app[SESSION] = session
        yield


def make_app(forward: Forwarder) -> web.Application:
    app = web.Application(client_max_size=MAX_BODY)
    app.cleanup_ctx.append(client_session)
    app.router.add_route("*", "/{tail:.*}", forward)
    return app


class Args(argparse.Namespace):
    # The defaults live here, not in add_argument: argparse keeps a value the namespace already has.
    agent_c: str
    port: int
    upstream: str
    hawk_api: str = "https://api.hawk.internal.trajectorylabs.com"


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--agent-c", required=True, help="agent-c checkout whose `hawk-token` mints")
    p.add_argument("--port", type=int, required=True, help="local port")
    p.add_argument("--upstream", required=True, help="middleman root")
    p.add_argument("--hawk-api", help=f"Hawk API that issues the token (default {Args.hawk_api})")
    a = p.parse_args(namespace=Args())
    # Hawk access tokens last an hour; mint again after 50 minutes.
    tokens = CachedCommandToken(
        command=["uv", "run", "--project", a.agent_c, "hawk-token", "--api-url", a.hawk_api], ttl=50 * 60
    )
    forward = Forwarder(upstream=a.upstream.rstrip("/"), tokens=tokens, port=a.port)
    web.run_app(make_app(forward), host="127.0.0.1", port=a.port)


if __name__ == "__main__":
    main()
