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
import os
import sys
import time
from collections.abc import AsyncIterator, Mapping
from dataclasses import dataclass, field
from typing import Protocol, final

from aiohttp import ClientResponse, ClientSession, ClientTimeout, web

# How each auth header carries a token; a client's decoy value is replaced in this format.
AUTH_FORMATS = {"authorization": "Bearer {}", "x-api-key": "{}", "x-goog-api-key": "{}"}
HOP_BY_HOP = {"host", "content-length", "transfer-encoding", "connection", "content-encoding"}
SESSION = web.AppKey("session", ClientSession)
CLUSTER_PREFIX = "/cluster"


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


def peer_uid(peer_port: int) -> int | None:
    """Owner of the local socket at 127.0.0.1:`peer_port`, the client end of a loopback connection
    (Linux only). /proc/net/tcp shows the address as little-endian hex and the uid in field 7."""
    want = f" 0100007F:{peer_port:04X} "
    with open("/proc/net/tcp") as f:
        next(f)  # header
        for line in f:
            if want in line and line.split()[1] == want.strip():
                return int(line.split()[7])
    return None


def swap_auth(name: str, value: str, token: str) -> str:
    fmt = AUTH_FORMATS.get(name.lower())
    return value if fmt is None else fmt.format(token)


def upstream_headers(headers: Mapping[str, str], token: str) -> dict[str, str]:
    return {k: swap_auth(k, v, token) for k, v in headers.items() if k.lower() not in HOP_BY_HOP}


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
    cluster: str
    tokens: TokenSource
    port: int

    async def __call__(self, req: web.Request) -> web.StreamResponse:
        if not is_local_client(req, self.port):
            raise web.HTTPForbidden(text="send any decoy API key to 127.0.0.1\n")
        # Linux machines here have other users (sre, ssm-user): any local user can open a loopback
        # port, and the proxy would hand them this user's token. Serve only the proxy's own user.
        if sys.platform == "linux":
            peer = req.transport.get_extra_info("peername") if req.transport else None
            if peer is None or peer_uid(peer[1]) != os.getuid():
                raise web.HTTPForbidden(text="this proxy serves only its own user\n")
        # Only the cluster gateway serves OpenRouter models; clients ask for it with a /cluster prefix.
        path = req.path_qs
        root = self.upstream
        if path.startswith(CLUSTER_PREFIX + "/"):
            path, root = path.removeprefix(CLUSTER_PREFIX), self.cluster
        headers = upstream_headers(req.headers, await self.tokens.get())
        async with req.app[SESSION].request(
            req.method, root + path, headers=headers, data=req.content, allow_redirects=False
        ) as up:
            return await relay(up, req)


async def client_session(app: web.Application) -> AsyncIterator[None]:
    async with ClientSession(timeout=ClientTimeout(total=None)) as session:
        app[SESSION] = session
        yield


def make_app(forward: Forwarder) -> web.Application:
    app = web.Application()
    app.cleanup_ctx.append(client_session)
    app.router.add_route("*", "/{tail:.*}", forward)
    return app


class Args(argparse.Namespace):
    # The defaults live here, not in add_argument: argparse keeps a value the namespace already has.
    agent_c: str = ""
    port: int = 8787
    upstream: str = "https://middleman.hawk.internal.trajectorylabs.com"
    cluster: str = "https://middleman-cluster.hawk.internal.trajectorylabs.com:8443"
    hawk_api: str = "https://api.hawk.internal.trajectorylabs.com"


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--agent-c", required=True, help="agent-c checkout whose `hawk-token` mints")
    p.add_argument("--port", type=int, help=f"local port (default {Args.port})")
    p.add_argument("--upstream", help=f"middleman root (default {Args.upstream})")
    p.add_argument("--cluster", help=f"middleman root for {CLUSTER_PREFIX}/ requests (default {Args.cluster})")
    p.add_argument("--hawk-api", help=f"Hawk API that issues the token (default {Args.hawk_api})")
    a = p.parse_args(namespace=Args())
    # Hawk access tokens last an hour; mint again after 50 minutes.
    tokens = CachedCommandToken(
        command=["uv", "run", "--project", a.agent_c, "hawk-token", "--api-url", a.hawk_api], ttl=50 * 60
    )
    forward = Forwarder(upstream=a.upstream.rstrip("/"), cluster=a.cluster.rstrip("/"), tokens=tokens, port=a.port)
    web.run_app(make_app(forward), host="127.0.0.1", port=a.port)


if __name__ == "__main__":
    main()
