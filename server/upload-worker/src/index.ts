/**
 * Vláčky upload worker: accepts one sealed world from the game and stores it in a
 * private GitHub repository as worlds/<device>/<name>. The game never holds a token.
 * The worker cannot read worlds (they are encrypted on the device) and logs or stores
 * neither IP addresses nor content.
 */
import { DurableObject } from "cloudflare:workers";

export interface Env {
	GITHUB_TOKEN: string;
	GITHUB_REPOSITORY: string;
	DAILY_LIMIT: string;
	MAX_BODY_BYTES: string;
	PER_DEVICE_LIMITER: RateLimit;
	PER_IP_LIMITER: RateLimit;
	DAILY_COUNTER: DurableObjectNamespace<DailyCounter>;
}

/** The only fields ever stored; the order is the stored order. */
export interface Envelope {
	v: number;
	alg: string;
	key: string;
	iv: string;
	data: string;
	mac: string;
}

export const ROUTE = "/v1/worlds";
/** Must match scripts/world_crypto.gd. */
export const ENVELOPE_VERSION = 1;
export const ENVELOPE_ALGORITHM = "RSA-PKCS1v15+AES-256-CBC+HMAC-SHA256";
const ENVELOPE_KEYS = ["alg", "data", "iv", "key", "mac", "v"];
/** RSA 2048, 3072 or 4096 bit wrapped keys. */
const WRAPPED_KEY_BYTES = [256, 384, 512];

const DEVICE = /^[0-9a-f]{16}$/;
const VERSION = /^[0-9]{1,4}(\.[0-9]{1,4}){1,3}(-[0-9A-Za-z.]{1,24})?$/;
/** <unix time>-<reason>[-<6 hex>].json; queues from builds before the suffix still hold names without it. */
const NAME = /^[0-9]{10}-[a-z][a-z0-9_]{0,31}(-[0-9a-f]{6})?\.json$/;
const REPOSITORY = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const BASE64 = /^[A-Za-z0-9+/]*={0,2}$/;

export default {
	async fetch(request: Request, env: Env): Promise<Response> {
		const url = new URL(request.url);
		if (url.pathname !== ROUTE) return reply(404, "not_found");
		if (request.method !== "POST") return reply(405, "method_not_allowed", { Allow: "POST" });
		const type = (request.headers.get("Content-Type") ?? "").split(";")[0].trim().toLowerCase();
		if (type !== "application/json") return reply(415, "unsupported_media_type");

		const device = request.headers.get("X-Vlacky-Device") ?? "";
		const version = request.headers.get("X-Vlacky-Version") ?? "";
		const name = request.headers.get("X-Vlacky-Name") ?? "";
		if (!DEVICE.test(device) || !VERSION.test(version) || !NAME.test(name)) return reply(400, "invalid_headers");

		// Keys are hashed so the address never appears even in the limiter's counters.
		const ip = request.headers.get("CF-Connecting-IP") ?? "";
		const [perIp, perDevice] = await Promise.all([digest(ip), digest(`${ip}|${device}`)]);
		const limits = await Promise.all([env.PER_IP_LIMITER.limit({ key: perIp }), env.PER_DEVICE_LIMITER.limit({ key: perDevice })]);
		if (limits.some((outcome) => !outcome.success)) return reply(429, "rate_limited", { "Retry-After": "60" });

		const maxBytes = positive(env.MAX_BODY_BYTES, 2 * 1024 * 1024);
		const declared = Number(request.headers.get("Content-Length") ?? "0");
		if (declared > maxBytes) return reply(413, "too_large");
		const body = await readLimited(request.body, maxBytes);
		if (body === null) return reply(413, "too_large");
		const envelope = parseEnvelope(body);
		if (envelope === null) return reply(400, "invalid_envelope");

		if (!env.GITHUB_TOKEN || !REPOSITORY.test(env.GITHUB_REPOSITORY ?? "")) return reply(500, "misconfigured");
		const now = new Date();
		const counter = env.DAILY_COUNTER.get(env.DAILY_COUNTER.idFromName("global"));
		if (!(await counter.take(utcDay(now), positive(env.DAILY_LIMIT, 500)))) {
			return reply(429, "daily_limit", { "Retry-After": String(secondsToUtcMidnight(now)) });
		}

		try {
			return await store(env, `worlds/${device}/${name}`, `Svět ${device}/${name} (${version})`, envelope);
		} catch {
			return reply(502, "upstream_unreachable");
		}
	},
} satisfies ExportedHandler<Env>;

/**
 * Counts upload attempts that passed every check and went on to GitHub (also those
 * GitHub then refused). Each UTC day has its own key, so a call delayed from yesterday
 * can never overwrite today's count.
 */
export class DailyCounter extends DurableObject<Env> {
	async take(day: string, limit: number): Promise<boolean> {
		const key = `attempts:${day}`;
		const count = (await this.ctx.storage.get<number>(key)) ?? 0;
		if (count >= limit) return false;
		await this.ctx.storage.put(key, count + 1);
		if (count === 0) {
			// First attempt of a day: forget days before yesterday.
			const old = await this.ctx.storage.list({ prefix: "attempts:", end: `attempts:${previousDay(day)}` });
			if (old.size > 0) await this.ctx.storage.delete([...old.keys()]);
		}
		return true;
	}
}

/** Writes the envelope; a refused write counts as stored only when the same envelope is already there. */
async function store(env: Env, path: string, message: string, envelope: Envelope): Promise<Response> {
	const text = JSON.stringify(envelope);
	const status = await put(env, path, message, text);
	if (status === 200 || status === 201) return reply(201);
	if (status !== 422) return upstreamError(status);
	// 422 has other causes too; only a stored envelope proves the file already exists.
	const existing = await stored(env, path);
	if (existing === "error" || existing === null) return upstreamError(422);
	if (sameEnvelope(existing, envelope)) return reply(409, "exists");
	// A different world under the same name (old names had no random suffix): keep both. The name
	// carries the full SHA-256 of the stored envelope, so it can only ever hold this very envelope;
	// clients cannot send such names (NAME allows at most a 6-hex suffix).
	const alternative = path.replace(/\.json$/, `-${await digest(text)}.json`);
	const retried = await put(env, alternative, message, text);
	if (retried === 200 || retried === 201) return reply(201);
	if (retried === 422) {
		const again = await stored(env, alternative);
		if (again !== "error" && again !== null && sameEnvelope(again, envelope)) return reply(409, "exists");
	}
	return upstreamError(retried);
}

async function put(env: Env, path: string, message: string, text: string): Promise<number> {
	const response = await fetch(contentsUrl(env, path), {
		method: "PUT",
		headers: githubHeaders(env, "application/vnd.github+json"),
		body: JSON.stringify({ message, content: btoa(text) }),
	});
	await response.body?.cancel();
	return response.status;
}

/** The envelope already stored at path, null when there is none or it is not an envelope, "error" when GitHub fails. */
async function stored(env: Env, path: string): Promise<Envelope | null | "error"> {
	const response = await fetch(contentsUrl(env, path), { headers: githubHeaders(env, "application/vnd.github.raw+json") });
	if (response.status === 404) {
		await response.body?.cancel();
		return null;
	}
	if (response.status !== 200) {
		await response.body?.cancel();
		return "error";
	}
	return parseEnvelope(new Uint8Array(await response.arrayBuffer()));
}

function contentsUrl(env: Env, path: string): string {
	return `https://api.github.com/repos/${env.GITHUB_REPOSITORY}/contents/${path}`;
}

function githubHeaders(env: Env, accept: string): Record<string, string> {
	return {
		Authorization: `Bearer ${env.GITHUB_TOKEN}`,
		Accept: accept,
		"X-GitHub-Api-Version": "2022-11-28",
		"User-Agent": "vlacky-upload-worker",
		"Content-Type": "application/json",
	};
}

function upstreamError(status: number): Response {
	console.error(`GitHub responded ${status}`);
	return reply(502, "upstream_error");
}

function sameEnvelope(a: Envelope, b: Envelope): boolean {
	return JSON.stringify(a) === JSON.stringify(b);
}

/**
 * Shape check only: the content is encrypted for the author and cannot be read here.
 * Returns a fresh envelope built from the checked fields, never the client's text.
 */
export function parseEnvelope(body: Uint8Array): Envelope | null {
	let parsed: unknown;
	try {
		parsed = JSON.parse(new TextDecoder("utf-8", { fatal: true, ignoreBOM: false }).decode(body));
	} catch {
		return null;
	}
	if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) return null;
	const fields = parsed as Record<string, unknown>;
	if (Object.keys(fields).sort().join() !== ENVELOPE_KEYS.join()) return null;
	if (fields.v !== ENVELOPE_VERSION || fields.alg !== ENVELOPE_ALGORITHM) return null;
	const key = decodedLength(fields.key);
	const data = decodedLength(fields.data);
	if (!WRAPPED_KEY_BYTES.includes(key) || decodedLength(fields.iv) !== 16 || decodedLength(fields.mac) !== 32 || data <= 0 || data % 16 !== 0) return null;
	return { v: ENVELOPE_VERSION, alg: ENVELOPE_ALGORITHM, key: fields.key as string, iv: fields.iv as string, data: fields.data as string, mac: fields.mac as string };
}

/** Bytes a strict, padded base64 string decodes to, or -1. */
function decodedLength(value: unknown): number {
	if (typeof value !== "string" || value.length % 4 !== 0 || !BASE64.test(value)) return -1;
	const padding = value.endsWith("==") ? 2 : value.endsWith("=") ? 1 : 0;
	return (value.length / 4) * 3 - padding;
}

async function readLimited(stream: ReadableStream<Uint8Array> | null, maxBytes: number): Promise<Uint8Array | null> {
	if (stream === null) return new Uint8Array();
	const reader = stream.getReader();
	const parts: Uint8Array[] = [];
	let size = 0;
	for (;;) {
		const { done, value } = await reader.read();
		if (done) break;
		size += value.byteLength;
		if (size > maxBytes) {
			await reader.cancel();
			return null;
		}
		parts.push(value);
	}
	const body = new Uint8Array(size);
	let offset = 0;
	for (const part of parts) {
		body.set(part, offset);
		offset += part.byteLength;
	}
	return body;
}

async function digest(text: string): Promise<string> {
	const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
	return [...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function utcDay(date: Date): string {
	return date.toISOString().slice(0, 10);
}

function previousDay(day: string): string {
	return utcDay(new Date(Date.parse(`${day}T00:00:00Z`) - 86_400_000));
}

function secondsToUtcMidnight(now: Date): number {
	const midnight = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1);
	return Math.max(1, Math.ceil((midnight - now.getTime()) / 1000));
}

function positive(value: string | undefined, fallback: number): number {
	const number = Number(value);
	return Number.isInteger(number) && number > 0 ? number : fallback;
}

function reply(status: number, error?: string, headers: Record<string, string> = {}): Response {
	return Response.json(error ? { error } : { ok: true }, { status, headers: { "Cache-Control": "no-store", ...headers } });
}
