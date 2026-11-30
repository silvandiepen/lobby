/** The App Review demo's browser approval and narrow HTTPS gateway. Run on the demo host only. */
import { timingSafeEqual } from "node:crypto";
import {
  createServer,
  request as upstreamRequest,
  type IncomingMessage,
  type ServerResponse,
} from "node:http";
import { join } from "node:path";
import { Api, option, readSecret, stateDir } from "./lib.ts";

const upstream = new URL(option("server", "http://127.0.0.1:8674"));
const port = Number(option("port", "8675"));
const state = stateDir();
const passphrase = readSecret(join(state, "tv-review.password"));
const manager = readSecret(join(state, "doorman.token"));
if (!passphrase || passphrase.length < 24 || !manager || upstream.hostname !== "127.0.0.1") {
  throw new Error("This gateway requires the demo credentials and a loopback server.");
}
const expected = Buffer.from(passphrase);
const api = new Api(upstream.href, manager);
const info = await api.call<{ name: string; claimed: boolean }>("GET", "/v1/server");
if (info.name !== "Lobby Demo" || !info.claimed)
  throw new Error("Expected a claimed Lobby Demo server.");

interface Pending {
  id: string;
  code: string | null;
  platform: string;
  expiresAt: number;
}

function reply(response: ServerResponse, status: number, message = ""): void {
  response.writeHead(status, {
    "Content-Type": "text/plain; charset=utf-8",
    "Cache-Control": "no-store",
  });
  response.end(message);
}

function page(response: ServerResponse, status = 200, message = ""): void {
  response.writeHead(status, {
    "Content-Type": "text/html; charset=utf-8",
    "Cache-Control": "no-store",
    "Content-Security-Policy":
      "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Robots-Tag": "noindex, nofollow",
  });
  response.end(`<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Pair Apple TV · Lobby Demo</title>
<style>
body{font:17px/1.5 system-ui;color:#f8f3ff;background:#191326;margin:0}
main{box-sizing:border-box;max-width:34rem;margin:8vh auto;padding:2rem}
label,input,button{display:block}input,button{box-sizing:border-box;font:inherit;margin:.45rem 0 1.1rem;padding:.65rem .8rem;border-radius:.5rem}input{width:100%}button{border:0;background:#eadfff;color:#241834;font-weight:650}
</style>
<main><h1>Pair Apple TV</h1>
<p>In Lobby on Apple TV, connect to the demo server address in the review notes and select <strong>Pair This Apple TV</strong>.</p>
<p role="status">${message}</p>
<form method="post" action="/review/tv">
<label for="password">Review password</label>
<input id="password" name="password" type="password" required maxlength="128" autocomplete="current-password">
<label for="code">Six-digit code shown on Apple TV</label>
<input id="code" name="code" type="text" required inputmode="numeric" pattern="[0-9 ]{6,7}" maxlength="7" autocomplete="one-time-code">
<button>Approve Apple TV</button>
</form></main></html>`);
}

let windowBegan = Date.now();
let approvalAttempts = 0;
async function approve(incoming: IncomingMessage, response: ServerResponse): Promise<void> {
  if (!/^application\/x-www-form-urlencoded(?:;|$)/i.test(incoming.headers["content-type"] ?? "")) {
    reply(response, 415);
    return;
  }
  let body = "";
  for await (const chunk of incoming) {
    body += String(chunk);
    if (body.length > 512) {
      reply(response, 413);
      return;
    }
  }
  const form = new URLSearchParams(body);
  const supplied = Buffer.from(form.get("password") ?? "");
  if (supplied.length !== expected.length || !timingSafeEqual(supplied, expected)) {
    page(response, 403, "Check the review password and try again.");
    return;
  }
  const code = (form.get("code") ?? "").replaceAll(" ", "");
  if (Date.now() - windowBegan >= 60_000) {
    windowBegan = Date.now();
    approvalAttempts = 0;
  }
  if (++approvalAttempts > 30) {
    page(response, 429, "Please wait a minute and try again.");
    return;
  }
  if (!/^\d{6}$/.test(code)) {
    page(response, 400, "Enter the six digits shown on your Apple TV.");
    return;
  }
  const { requests } = await api.call<{ requests: Pending[] }>("GET", "/v1/pairing/requests");
  const matching = requests.filter(
    (pending) =>
      pending.platform === "tvos" && pending.code === code && pending.expiresAt > Date.now(),
  );
  if (matching.length !== 1) {
    page(
      response,
      404,
      "That code is unavailable. Show a new code on your Apple TV and try again.",
    );
    return;
  }
  await api.call("POST", "/v1/pairing/approve", { requestId: matching[0]!.id, access: "viewer" });
  page(response, 200, "Approved. The viewer picker will open on your Apple TV.");
}

const viewerReads =
  /^\/v1\/(?:me|status|profiles(?:\/[a-zA-Z0-9_-]+\/(?:progress|subtitle-offsets\/[a-zA-Z0-9_-]+))?|library(?:\/query)?|categories|popular|kids\/code|music\/(?:library|status)|search|items\/[a-zA-Z0-9_-]+|(?:artwork|logos)\/[a-zA-Z0-9_.-]+|assets\/[a-zA-Z0-9_-]+\/(?:content|prepared\/[a-zA-Z0-9_.-]+\/(?:subtitles\/)?[a-zA-Z0-9_.-]+|subtitles\/[a-zA-Z0-9_.-]+))$/;
function allowed(method: string, path: string): boolean {
  switch (method) {
    case "GET":
    case "HEAD":
      return path === "/v1/server" || viewerReads.test(path);
    case "POST":
      return /^\/v1\/(?:pairing\/requests(?:\/[a-zA-Z0-9_-]+\/collect)?|kids\/code\/check|assets\/[a-zA-Z0-9_-]+\/playback)$/.test(
        path,
      );
    case "PUT":
      return /^\/v1\/profiles\/[a-zA-Z0-9_-]+\/(?:progress|subtitle-offsets)\/[a-zA-Z0-9_-]+$/.test(
        path,
      );
    default:
      return false;
  }
}

const forwardedHeaders = [
  "accept",
  "accept-encoding",
  "authorization",
  "cookie",
  "content-length",
  "content-type",
  "if-none-match",
  "if-modified-since",
  "if-range",
  "range",
] as const;

function proxy(incoming: IncomingMessage, response: ServerResponse, url: URL): void {
  const headers = Object.fromEntries(
    forwardedHeaders
      .filter((header) => incoming.headers[header] !== undefined)
      .map((header) => [header, incoming.headers[header]]),
  );
  const target = upstreamRequest(
    upstream,
    {
      method: incoming.method,
      path: url.pathname + url.search,
      headers,
      timeout: 30_000,
    },
    (backend) => {
      const {
        connection,
        "keep-alive": keepAlive,
        "transfer-encoding": transfer,
        ...remaining
      } = backend.headers;
      void connection;
      void keepAlive;
      void transfer;
      response.writeHead(backend.statusCode ?? 502, {
        ...remaining,
        "Cache-Control": "private, no-store",
      });
      backend.on("error", () => response.destroy());
      backend.pipe(response);
    },
  );
  target.on("timeout", () => target.destroy());
  target.on("error", () => (response.headersSent ? response.destroy() : reply(response, 502)));
  response.on("close", () => target.destroy());
  incoming.pipe(target);
}

createServer(async (incoming, response) => {
  try {
    const url = new URL(incoming.url ?? "/", upstream);
    const method = incoming.method ?? "";
    if (url.pathname === "/" && method === "GET") {
      response.writeHead(303, { Location: "/review/tv" }).end();
    } else if (url.pathname === "/review/tv" && method === "GET") {
      page(response);
    } else if (url.pathname === "/review/tv" && method === "POST") {
      await approve(incoming, response);
    } else if (allowed(method, url.pathname)) {
      proxy(incoming, response, url);
    } else {
      reply(response, 404);
    }
  } catch {
    if (response.headersSent) response.destroy();
    else reply(response, 503, "The review demo is temporarily unavailable.");
  }
}).listen(port, "127.0.0.1");
