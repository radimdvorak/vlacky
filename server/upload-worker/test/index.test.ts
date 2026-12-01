import { reset, runInDurableObject } from "cloudflare:test";
import { env as testEnv } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import worker, { DailyCounter, ENVELOPE_ALGORITHM, type Env, parseEnvelope } from "../src/index";
import sealedByGame from "./fixtures/sealed-world.json";

const env = testEnv as unknown as Env;
const URL_ = "https://upload.example/v1/worlds";
const DEVICE = "0123456789abcdef";

function random(bytes: number): string {
	return btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(bytes))));
}

function envelope(overrides: Record<string, unknown> = {}): Record<string, unknown> {
	return { v: 1, alg: ENVELOPE_ALGORITHM, key: random(512), iv: random(16), data: random(64), mac: random(32), ...overrides };
}

function upload(body: unknown = envelope(), headers: Record<string, string> = {}, init: RequestInit = {}): Request {
	return new Request(URL_, {
		method: "POST",
		headers: {
			"Content-Type": "application/json",
			"X-Vlacky-Device": DEVICE,
			"X-Vlacky-Version": "0.26.1",
			"X-Vlacky-Name": "1764576000-reset.json",
			"CF-Connecting-IP": "203.0.113.5",
			...headers,
		},
		body: typeof body === "string" ? body : JSON.stringify(body),
		...init,
	});
}

function github(status = 201) {
	return vi.spyOn(globalThis, "fetch").mockImplementation(async () => new Response("{}", { status }));
}

/** GitHub double: PUT answers come from putStatuses in order, GET returns the stored file (or a status). */
function githubWith(putStatuses: number[], files: Record<string, string | number> = {}) {
	return vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
		const url = String(input);
		if ((init?.method ?? "GET") === "PUT") return new Response("{}", { status: putStatuses.shift() ?? 201 });
		const file = Object.entries(files).find(([path]) => url.endsWith(path))?.[1];
		if (typeof file === "string") return new Response(file, { status: 200 });
		return new Response("{}", { status: typeof file === "number" ? file : 404 });
	});
}

function requests(calls: ReturnType<typeof githubWith>): [string, string][] {
	return calls.mock.calls.map(([input, init]) => [init?.method ?? "GET", String(input)]);
}

const allow: RateLimit = { limit: async () => ({ success: true }) };

async function send(request: Request, overrides: Partial<Env> = {}): Promise<Response> {
	return worker.fetch(request, { ...env, PER_DEVICE_LIMITER: allow, PER_IP_LIMITER: allow, ...overrides });
}

afterEach(async () => {
	vi.restoreAllMocks();
	await reset();
});

describe("accepted upload", () => {
	it("stores the sealed world as worlds/<device>/<name> in the private repository", async () => {
		const calls = github(201);
		const sealed = envelope();
		const response = await send(upload(sealed));
		expect(response.status).toBe(201);
		expect(await response.json()).toEqual({ ok: true });
		expect(calls).toHaveBeenCalledOnce();
		const [url, init] = calls.mock.calls[0] as [string, RequestInit];
		expect(url).toBe(`https://api.github.com/repos/radimdvorak/vlacky-svety/contents/worlds/${DEVICE}/1764576000-reset.json`);
		expect(init.method).toBe("PUT");
		expect((init.headers as Record<string, string>).Authorization).toBe("Bearer test-token");
		const sent = JSON.parse(init.body as string);
		expect(JSON.parse(atob(sent.content))).toEqual(sealed);
		expect(sent.message).toContain("0.26.1");
	});

	it("stores a fresh envelope built only from the checked fields, not the client's text", async () => {
		const calls = github(201);
		const sealed = envelope();
		const body = `{ "mac" : "${sealed.mac}",\n "data": "${sealed.data}", "iv": "${sealed.iv}", "key": "${sealed.key}", "alg": "${ENVELOPE_ALGORITHM}", "v": 1.0 }`;
		expect((await send(upload(body))).status).toBe(201);
		const stored = atob(JSON.parse((calls.mock.calls[0][1] as RequestInit).body as string).content);
		expect(stored).not.toBe(body);
		expect(stored).toBe(JSON.stringify({ v: 1, alg: ENVELOPE_ALGORITHM, key: sealed.key, iv: sealed.iv, data: sealed.data, mac: sealed.mac }));
	});

	it.each(["1764576000-reset.json", "1764576000-reset-a1b2c3.json", "1764576000-generated-000fff.json"])("accepts the queue file name %s", async (name) => {
		const calls = github(201);
		expect((await send(upload(envelope(), { "X-Vlacky-Name": name }))).status).toBe(201);
		expect(String(calls.mock.calls[0][0]).endsWith(`/worlds/${DEVICE}/${name}`)).toBe(true);
	});

	it("accepts an envelope sealed by the game itself", async () => {
		github(201);
		expect(parseEnvelope(new TextEncoder().encode(JSON.stringify(sealedByGame)))).toEqual(sealedByGame);
		expect((await send(upload(sealedByGame))).status).toBe(201);
	});

	it("never forwards the client's IP address or headers to GitHub", async () => {
		const calls = github(201);
		await send(upload());
		const [, init] = calls.mock.calls[0] as [string, RequestInit];
		expect(JSON.stringify(init)).not.toContain("203.0.113.5");
	});
});

describe("request checks", () => {
	it("serves only POST on /v1/worlds with JSON", async () => {
		const calls = github();
		expect((await send(new Request("https://upload.example/other", { method: "POST" }))).status).toBe(404);
		const get = await send(new Request(URL_));
		expect(get.status).toBe(405);
		expect(get.headers.get("Allow")).toBe("POST");
		expect((await send(upload(envelope(), { "Content-Type": "text/plain" }))).status).toBe(415);
		expect((await send(upload(envelope(), { "Content-Type": "application/json; charset=utf-8" }))).status).toBe(201);
		expect(calls).toHaveBeenCalledOnce();
	});

	it.each([
		["X-Vlacky-Device", "0123456789ABCDEF"],
		["X-Vlacky-Device", "../../etc/passwd"],
		["X-Vlacky-Device", ""],
		["X-Vlacky-Name", "../1764576000-reset.json"],
		["X-Vlacky-Name", "1764576000-reset/x.json"],
		["X-Vlacky-Name", "1764576000-reset.txt"],
		["X-Vlacky-Name", "reset.json"],
		["X-Vlacky-Name", "1764576000-reset-a1b2c3/../x.json"],
		["X-Vlacky-Name", "1764576000-reset-A1B2C3.json"],
		["X-Vlacky-Name", "1764576000-reset-a1b2.json"],
		["X-Vlacky-Name", "1764576000-reset-a1b2c3-d4e5f6.json"],
		["X-Vlacky-Version", "1.0; rm"],
		["X-Vlacky-Version", ""],
	])("rejects %s = %j", async (header, value) => {
		const calls = github();
		const response = await send(upload(envelope(), { [header]: value }));
		expect(response.status).toBe(400);
		expect(await response.json()).toEqual({ error: "invalid_headers" });
		expect(calls).not.toHaveBeenCalled();
	});

	it.each([
		["not JSON", "{"],
		["an array", "[]"],
		["a missing field", (({ mac, ...rest }) => rest)(envelope())],
		["an extra field", envelope({ world: {} })],
		["another version", envelope({ v: 2 })],
		["another algorithm", envelope({ alg: "none" })],
		["a short iv", envelope({ iv: random(8) })],
		["a short mac", envelope({ mac: random(16) })],
		["an odd wrapped key", envelope({ key: random(100) })],
		["unaligned data", envelope({ data: random(65) })],
		["empty data", envelope({ data: "" })],
		["non-base64 data", envelope({ data: "!!!!".repeat(16) })],
		["readable content", envelope({ data: { tracks: [] } })],
	])("rejects an envelope with %s", async (_, body) => {
		const calls = github();
		const response = await send(upload(body as unknown));
		expect(response.status).toBe(400);
		expect(await response.json()).toEqual({ error: "invalid_envelope" });
		expect(calls).not.toHaveBeenCalled();
	});

	it("refuses bodies over the size limit", async () => {
		const calls = github();
		const small = { MAX_BODY_BYTES: "1000" };
		expect((await send(upload(envelope({ data: random(4096) })), small)).status).toBe(413);
		const declared = upload(envelope(), { "Content-Length": "999999999" });
		expect((await send(declared)).status).toBe(413);
		expect(calls).not.toHaveBeenCalled();
	});
});

describe("abuse limits", () => {
	it("answers 429 when a short-term limiter refuses", async () => {
		const calls = github();
		const deny: RateLimit = { limit: async () => ({ success: false }) };
		const response = await send(upload(), { PER_DEVICE_LIMITER: deny });
		expect(response.status).toBe(429);
		expect(response.headers.get("Retry-After")).toBe("60");
		expect((await send(upload(), { PER_IP_LIMITER: deny })).status).toBe(429);
		expect(calls).not.toHaveBeenCalled();
	});

	it("passes hashed keys to the limiters, never the IP address", async () => {
		github();
		const keys: string[] = [];
		const record: RateLimit = { limit: async ({ key }) => (keys.push(key), { success: true }) };
		await send(upload(), { PER_DEVICE_LIMITER: record, PER_IP_LIMITER: record });
		expect(keys).toHaveLength(2);
		for (const key of keys) expect(key).toMatch(/^[0-9a-f]{64}$/);
	});

	it("limits one device and address with the real Cloudflare binding", async () => {
		github();
		const statuses: number[] = [];
		for (let i = 0; i < 12; i++) {
			const name = `17645760${String(i).padStart(2, "0")}-reset.json`;
			statuses.push((await worker.fetch(upload(envelope(), { "X-Vlacky-Name": name, "CF-Connecting-IP": "198.51.100.7" }), env)).status);
		}
		expect(statuses.slice(0, 10).every((status) => status === 201)).toBe(true);
		expect(statuses.slice(10)).toEqual([429, 429]);
	});

	it("stops all uploads for the day at DAILY_LIMIT", async () => {
		const calls = github();
		const limited = { DAILY_LIMIT: "2" };
		const responses = [];
		for (let i = 0; i < 3; i++) responses.push(await send(upload(envelope(), { "X-Vlacky-Device": `00000000000000a${i}` }), limited));
		expect(responses.map((response) => response.status)).toEqual([201, 201, 429]);
		expect(await responses[2].json()).toEqual({ error: "daily_limit" });
		const wait = Number(responses[2].headers.get("Retry-After"));
		expect(wait >= 1 && wait <= 86_400).toBe(true);
		expect(calls).toHaveBeenCalledTimes(2);
	});

	it("counts each UTC day under its own key, so a late call for yesterday leaves today alone", async () => {
		const counter = env.DAILY_COUNTER.get(env.DAILY_COUNTER.idFromName("days"));
		expect([await counter.take("2026-12-01", 2), await counter.take("2026-12-01", 2), await counter.take("2026-12-01", 2)]).toEqual([true, true, false]);
		expect(await counter.take("2026-11-30", 2)).toBe(true);
		expect(await counter.take("2026-12-01", 2)).toBe(false);
		expect(await counter.take("2026-12-03", 2)).toBe(true);
		const keys = await runInDurableObject(counter, async (_: DailyCounter, state) => [...(await state.storage.list()).keys()]);
		expect(keys).toEqual(["attempts:2026-12-03"]);
	});
});

describe("GitHub responses", () => {
	it("reports 409 only when the same envelope is already stored at that path", async () => {
		const sealed = envelope();
		const reordered = JSON.stringify({ mac: sealed.mac, data: sealed.data, iv: sealed.iv, key: sealed.key, alg: sealed.alg, v: 1 }, null, 2);
		const calls = githubWith([422], { "1764576000-reset.json": reordered });
		const response = await send(upload(sealed));
		expect(response.status).toBe(409);
		expect(await response.json()).toEqual({ error: "exists" });
		expect(requests(calls).map(([method]) => method)).toEqual(["PUT", "GET"]);
		const init = calls.mock.calls[1][1];
		expect((init?.headers as Record<string, string>).Accept).toBe("application/vnd.github.raw+json");
	});

	it.each([
		["no file at the path", 404],
		["GitHub failing to read it", 500],
		["something that is not an envelope", '{"note": 1}'],
	])("turns 422 with %s into 502 so the game retries", async (_, file) => {
		githubWith([422], { "1764576000-reset.json": file });
		expect((await send(upload())).status).toBe(502);
	});

	it("keeps a different world that collides with an old name under a content-hash name", async () => {
		const calls = githubWith([422, 201], { "1764576000-reset.json": JSON.stringify(envelope()) });
		expect((await send(upload())).status).toBe(201);
		const sent = requests(calls);
		expect(sent.map(([method]) => method)).toEqual(["PUT", "GET", "PUT"]);
		expect(sent[2][1]).toMatch(new RegExp(`/worlds/${DEVICE}/1764576000-reset-[0-9a-f]{64}\\.json$`));
	});

	it("names the content-hash file after the full SHA-256 of the stored envelope", async () => {
		const sealed = envelope();
		const calls = githubWith([422, 201], { "1764576000-reset.json": JSON.stringify(envelope()) });
		expect((await send(upload(sealed))).status).toBe(201);
		const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(JSON.stringify(sealed)));
		const hex = [...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
		expect(requests(calls)[2][1].endsWith(`/1764576000-reset-${hex}.json`)).toBe(true);
	});

	it("never reports 409 when the content-hash name holds a different envelope", async () => {
		vi.spyOn(globalThis, "fetch").mockImplementation(async (_, init) => {
			if ((init?.method ?? "GET") === "PUT") return new Response("{}", { status: 422 });
			return new Response(JSON.stringify(envelope()), { status: 200 });
		});
		expect((await send(upload())).status).toBe(502);
	});

	it("reports 409 when the content-hash name already holds the same world", async () => {
		const sealed = envelope();
		const other = envelope();
		const calls = vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
			if ((init?.method ?? "GET") === "PUT") return new Response("{}", { status: 422 });
			return new Response(JSON.stringify(String(input).endsWith("1764576000-reset.json") ? other : sealed), { status: 200 });
		});
		expect((await send(upload(sealed))).status).toBe(409);
		expect(requests(calls).map(([method]) => method)).toEqual(["PUT", "GET", "PUT", "GET"]);
	});

	it.each([401, 403, 409, 500, 503])("turns GitHub %i into 502 so the game retries later", async (status) => {
		github(status);
		expect((await send(upload())).status).toBe(502);
	});

	it("answers 502 when GitHub cannot be reached", async () => {
		vi.spyOn(globalThis, "fetch").mockRejectedValue(new Error("offline"));
		expect((await send(upload())).status).toBe(502);
	});

	it("answers 500 without a token", async () => {
		const calls = github();
		expect((await send(upload(), { GITHUB_TOKEN: "" })).status).toBe(500);
		expect(calls).not.toHaveBeenCalled();
	});
});
