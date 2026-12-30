// The radio of Sunward - the only part of the game that is online.
//
// It knows for every player: a call sign, a friend code, how far they are, one creature for the picture and the team
// they left behind for friendly fights. No e-mail, no password, no chat. Everything heavy (planets, creatures, films,
// sounds) is in the game on the player's own computer; what travels here is a few hundred bytes of JSON.
//
// One endpoint: POST /api  {"op": "...", ...}  with the header  Authorization: Bearer <token>
import { DurableObject } from "cloudflare:workers";

const DAY = 86400;
const TORCH_BURNS = DAY;          // a torch burns for a day
const MAX_FRIENDS = 50;
const MAX_BODY = 16 * 1024;
const MAX_ARMY = 5;
const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";     // (no 0/O, 1/I/L)

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (request.method === "GET" && url.pathname === "/") {
			return new Response("Sunward radio: on air\n", { headers: { "content-type": "text/plain" } });
		}
		if (request.method !== "POST" || url.pathname !== "/api") return json({ error: "not_found" }, 404);
		if (Number(request.headers.get("content-length") || 0) > MAX_BODY) return json({ error: "too_big" }, 413);
		const text = await request.text();
		if (text.length > MAX_BODY) return json({ error: "too_big" }, 413);
		let body;
		try { body = JSON.parse(text); } catch { return json({ error: "bad_json" }, 400); }
		if (body === null || typeof body !== "object" || Array.isArray(body)) return json({ error: "bad_json" }, 400);
		const token = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "").trim();
		const ip = request.headers.get("cf-connecting-ip") || "local";
		const radio = env.RADIO.get(env.RADIO.idFromName("main"));
		const [status, answer] = await radio.handle(body, token, ip);
		return json(answer, status);
	},
};

function json(data, status = 200) {
	return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
}

const now = () => Math.floor(Date.now() / 1000);
const day = (t = now()) => Math.floor(t / DAY);
const week = (t = now()) => Math.floor((day(t) + 3) / 7);       // (weeks begin on Monday, UTC)

async function sha(s) {
	const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
	return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function random_token() {
	const b = crypto.getRandomValues(new Uint8Array(32));
	return [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
}

function random_code() {
	let s = "";
	while (s.length < 8) {
		for (const b of crypto.getRandomValues(new Uint8Array(16))) {
			if (b < 248 && s.length < 8) s += ALPHABET[b % 31];       // (248 = 8 x 31: every letter equally often)
		}
	}
	return s;
}

/** A call sign: letters, digits, spaces and - _ . '  - 2 to 16 of them */
export function clean_name(v) {
	return String(v ?? "").normalize("NFKC").replace(/[^\p{L}\p{N} _.'-]/gu, "").replace(/\s+/g, " ").trim().slice(0, 16).trim();
}

const clean_code = (v) => String(v ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8);
const whole = (v, lo, hi) => Math.min(hi, Math.max(lo, Math.floor(Number(v)) || 0));
const word = (v) => String(v ?? "").replace(/[^a-z0-9_]/g, "").slice(0, 32);

/** A creature as it may travel: only known fields, short words and small numbers (the game checks them again) */
export function clean_unit(u, with_cell) {
	if (u === null || typeof u !== "object" || !Array.isArray(u.species)) return null;
	const species = u.species.slice(0, 4).map(word).filter(Boolean);
	if (species.length === 0) return null;
	const out = { name: clean_name(u.name) || "?", species, lvl: whole(u.lvl, 1, 50), id: whole(u.id, 0, 1e6) };
	if (u.parts !== null && typeof u.parts === "object") {
		out.parts = {};
		for (const k of ["body", "head", "wings", "tail"]) out.parts[k] = String(u.parts[k] ?? "").replace(/[^a-z0-9_*.]/g, "").slice(0, 40);
	}
	if (Array.isArray(u.traits)) out.traits = u.traits.slice(0, 8).map(word).filter(Boolean);
	if (u.legend === true) out.legend = true;
	if (with_cell) {
		if (!Array.isArray(u.cell)) return null;
		out.cell = [whole(u.cell[0], 0, 7), whole(u.cell[1], 0, 7)];
	}
	return out;
}

export class Radio extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.sql = ctx.storage.sql;
		this.rate = new Map();         // who -> [tokens left, last time] (only in memory: addresses are never stored)
		this.sql.exec(`
			CREATE TABLE IF NOT EXISTS players (id INTEGER PRIMARY KEY, code TEXT UNIQUE, token TEXT UNIQUE, name TEXT, created INTEGER,
				seen INTEGER, freed INTEGER DEFAULT 0, crew INTEGER DEFAULT 0, face TEXT DEFAULT '', army TEXT DEFAULT '', army_at INTEGER DEFAULT 0);
			CREATE TABLE IF NOT EXISTS friends (a INTEGER, b INTEGER, state INTEGER, asked_by INTEGER, since INTEGER, points INTEGER DEFAULT 0,
				PRIMARY KEY (a, b)) WITHOUT ROWID;
			CREATE INDEX IF NOT EXISTS friends_b ON friends (b);
			CREATE TABLE IF NOT EXISTS torches (src INTEGER, dst INTEGER, at INTEGER, PRIMARY KEY (dst, src)) WITHOUT ROWID;
			CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY AUTOINCREMENT, dst INTEGER, src INTEGER, kind TEXT, n INTEGER, at INTEGER);
			CREATE INDEX IF NOT EXISTS events_dst ON events (dst, id);
			CREATE TABLE IF NOT EXISTS duels (src INTEGER, dst INTEGER, day INTEGER, wins INTEGER, losses INTEGER,
				PRIMARY KEY (src, dst, day)) WITHOUT ROWID;
		`);
	}

	/** A bucket that refills: true = go on, false = too much at once */
	allow(who, size, per_second) {
		const t = Date.now() / 1000;
		let [left, last] = this.rate.get(who) || [size, t];
		left = Math.min(size, left + (t - last) * per_second);
		if (this.rate.size > 20000) this.rate.clear();
		if (left < 1) { this.rate.set(who, [left, t]); return false; }
		this.rate.set(who, [left - 1, t]);
		return true;
	}

	one(q, ...p) { return this.sql.exec(q, ...p).toArray()[0]; }
	all(q, ...p) { return this.sql.exec(q, ...p).toArray(); }

	async handle(body, token, ip) {
		const op = String(body.op || "");
		if (op === "join") {
			if (!this.allow("join " + ip, 60, 60 / 3600)) return [429, { error: "slow_down" }];
			return this.join(body);
		}
		if (!/^[0-9a-f]{64}$/.test(token)) return [401, { error: "who" }];
		const me = this.one("SELECT * FROM players WHERE token = ?", await sha(token));
		if (!me) return this.allow("guess " + ip, 20, 0.05) ? [401, { error: "who" }] : [429, { error: "slow_down" }];
		if (!this.allow("p" + me.id, 40, 1)) return [429, { error: "slow_down" }];
		const ops = { sync: this.sync, add: this.add, answer: this.answer, remove: this.remove, torch: this.torch, signal: this.signal,
			army: this.army, get_army: this.get_army, duel: this.duel, leave: this.leave };
		if (!Object.hasOwn(ops, op)) return [400, { error: "op" }];
		const f = ops[op];
		return this.ctx.storage.transactionSync(() => f.call(this, me, body));
	}

	async join(body) {
		const name = clean_name(body.name);
		if (name.length < 2) return [400, { error: "name" }];
		const token = random_token();
		const hash = await sha(token);
		for (let i = 0; i < 5; i++) {
			const code = random_code();
			if (this.one("SELECT id FROM players WHERE code = ?", code)) continue;
			this.sql.exec("INSERT INTO players (code, token, name, created, seen) VALUES (?, ?, ?, ?, ?)", code, hash, name, now(), now());
			return [200, { code, token, name }];
		}
		return [503, { error: "again" }];
	}

	/** The friendship of two players: always kept with the smaller number first */
	pair(x, y) { return this.one("SELECT * FROM friends WHERE a = ? AND b = ?", Math.min(x, y), Math.max(x, y)); }

	/** A friend by code: [their row, the friendship] or an error */
	friend(me, body) {
		const you = this.one("SELECT * FROM players WHERE code = ?", clean_code(body.code));
		const p = you && this.pair(me.id, you.id);
		return p && p.state === 1 ? [you, p] : null;
	}

	points(p, n) { this.sql.exec("UPDATE friends SET points = points + ? WHERE a = ? AND b = ?", n, p.a, p.b); }

	tell(dst, src, kind, n = 0) {
		this.sql.exec("INSERT INTO events (dst, src, kind, n, at) VALUES (?, ?, ?, ?, ?)", dst, src, kind, n, now());
		this.sql.exec("DELETE FROM events WHERE dst = ? AND id <= (SELECT id FROM events WHERE dst = ? ORDER BY id DESC LIMIT 1 OFFSET 60)", dst, dst);
	}

	/** "Here I am, this is how far I am - what is new?" */
	sync(me, body) {
		const t = now();
		const me2 = { ...me };
		const p = body.me;
		if (p && typeof p === "object") {
			const name = clean_name(p.name);
			if (name.length >= 2) me2.name = name;
			me2.freed = whole(p.freed, 0, 8);
			me2.crew = whole(p.crew, 0, 999);
			const face = clean_unit(p.face, false);
			if (face) me2.face = JSON.stringify(face);
		}
		const news = me2.name !== me.name || me2.freed !== me.freed || me2.crew !== me.crew || me2.face !== me.face;
		if (news || t - me.seen > 60) {
			this.sql.exec("UPDATE players SET name = ?, freed = ?, crew = ?, face = ?, seen = ? WHERE id = ?", me2.name, me2.freed, me2.crew, me2.face, t, me.id);
		}
		const got = whole(body.got, 0, Number.MAX_SAFE_INTEGER);
		if (got > 0) this.sql.exec("DELETE FROM events WHERE dst = ? AND id <= ?", me.id, got);
		const events = this.all(`SELECT e.id, e.kind, e.n, e.at, p.name, p.code FROM events e JOIN players p ON p.id = e.src WHERE e.dst = ? ORDER BY e.id LIMIT 30`, me.id);
		const alive = t - TORCH_BURNS;
		const to_me = this.all("SELECT t.src, t.at, p.name FROM torches t JOIN players p ON p.id = t.src WHERE t.dst = ? AND t.at > ? ORDER BY t.at", me.id, alive);
		const rows = this.all(`SELECT f.*, p.id AS pid, p.code, p.name, p.seen, p.freed, p.crew, p.face, p.army_at,
			(SELECT at FROM torches WHERE dst = p.id AND src = ?1 AND at > ?2) AS lit
			FROM friends f JOIN players p ON p.id = CASE WHEN f.a = ?1 THEN f.b ELSE f.a END WHERE f.a = ?1
			UNION ALL SELECT f.*, p.id AS pid, p.code, p.name, p.seen, p.freed, p.crew, p.face, p.army_at,
			(SELECT at FROM torches WHERE dst = p.id AND src = ?1 AND at > ?2) AS lit
			FROM friends f JOIN players p ON p.id = f.a WHERE f.b = ?1`, me.id, alive);
		const monday = week(t) * 7 - 3;
		const mine = new Map(this.all("SELECT dst, SUM(wins) AS w FROM duels WHERE src = ? AND day >= ? GROUP BY dst", me.id, monday).map((r) => [r.dst, r.w]));
		const theirs = new Map(this.all("SELECT src, SUM(wins) AS w FROM duels WHERE dst = ? AND day >= ? GROUP BY src", me.id, monday).map((r) => [r.src, r.w]));
		const friends = [], asks = [], asked = [];
		for (const r of rows) {
			if (r.state === 1) {
				friends.push({ code: r.code, name: r.name, ago: t - r.seen, freed: r.freed, crew: r.crew, face: r.face ? JSON.parse(r.face) : null,
					army: r.army_at > 0, points: r.points, lit: r.lit ? r.lit + TORCH_BURNS - t : 0, wins: mine.get(r.pid) || 0, losses: theirs.get(r.pid) || 0 });
			} else if (r.asked_by === me.id) asked.push({ code: r.code, name: r.name });
			else asks.push({ code: r.code, name: r.name, freed: r.freed });
		}
		friends.sort((x, y) => x.ago - y.ago);
		return [200, { now: t, code: me.code, name: me2.name, army: me.army_at > 0, friends, asks, asked, events,
			torches: to_me.map((r) => ({ name: r.name, left: r.at + TORCH_BURNS - t })) }];
	}

	add(me, body) {
		if (!this.allow("add " + me.id, 12, 0.05)) return [429, { error: "slow_down" }];
		const code = clean_code(body.code);
		if (code === me.code) return [400, { error: "you" }];
		const you = this.one("SELECT id, name FROM players WHERE code = ?", code);
		if (!you) return [404, { error: "no_such_code" }];
		const p = this.pair(me.id, you.id);
		if (p && p.state === 1) return [409, { error: "already" }];
		if (p && p.asked_by === me.id) return [409, { error: "waiting" }];
		if (this.full(me.id)) return [409, { error: "full" }];
		if (p) return this.befriend(me, you, p);                 // (both asked)
		const waiting = this.one("SELECT COUNT(*) AS n FROM friends WHERE (a = ?1 OR b = ?1) AND state = 0", you.id).n;
		if (waiting >= 60) return [409, { error: "full" }];
		this.sql.exec("INSERT INTO friends (a, b, state, asked_by, since) VALUES (?, ?, 0, ?, ?)", Math.min(me.id, you.id), Math.max(me.id, you.id), me.id, now());
		this.tell(you.id, me.id, "ask");
		return [200, { ok: true, name: you.name, friends: false }];
	}

	full(id) { return this.one("SELECT COUNT(*) AS n FROM friends WHERE (a = ?1 OR b = ?1) AND state = 1", id).n >= MAX_FRIENDS; }

	befriend(me, you, p) {
		if (this.full(me.id) || this.full(you.id)) return [409, { error: "full" }];
		this.sql.exec("UPDATE friends SET state = 1, since = ? WHERE a = ? AND b = ?", now(), p.a, p.b);
		this.tell(you.id, me.id, "friend");
		return [200, { ok: true, name: you.name, friends: true }];
	}

	answer(me, body) {
		const you = this.one("SELECT id, name FROM players WHERE code = ?", clean_code(body.code));
		const p = you && this.pair(me.id, you.id);
		if (!p || p.state !== 0 || p.asked_by === me.id) return [404, { error: "no_such_code" }];
		if (body.yes === true) return this.befriend(me, you, p);
		this.sql.exec("DELETE FROM friends WHERE a = ? AND b = ?", p.a, p.b);
		return [200, { ok: true }];
	}

	remove(me, body) {
		const you = this.one("SELECT id FROM players WHERE code = ?", clean_code(body.code));
		if (!you) return [404, { error: "no_such_code" }];
		this.sql.exec("DELETE FROM friends WHERE a = ? AND b = ?", Math.min(me.id, you.id), Math.max(me.id, you.id));
		this.sql.exec("DELETE FROM torches WHERE (src = ?1 AND dst = ?2) OR (src = ?2 AND dst = ?1)", me.id, you.id);
		this.sql.exec("DELETE FROM events WHERE (src = ?1 AND dst = ?2) OR (src = ?2 AND dst = ?1)", me.id, you.id);
		return [200, { ok: true }];
	}

	/** Light a torch on a friend's ship: one per friend, it burns for a day */
	torch(me, body) {
		const f = this.friend(me, body);
		if (!f) return [404, { error: "no_such_code" }];
		const [you, p] = f;
		const t = now();
		const old = this.one("SELECT at FROM torches WHERE dst = ? AND src = ?", you.id, me.id);
		if (old && old.at > t - TORCH_BURNS) return [409, { error: "burning", left: old.at + TORCH_BURNS - t }];
		this.sql.exec("INSERT OR REPLACE INTO torches (src, dst, at) VALUES (?, ?, ?)", me.id, you.id, t);
		// (both torches burn at the same time: the friendship grows twice as fast)
		const back = this.one("SELECT at FROM torches WHERE dst = ? AND src = ?", me.id, you.id);
		const n = back && back.at > t - TORCH_BURNS ? 2 : 1;
		this.points(p, n);
		this.tell(you.id, me.id, "torch", n);
		return [200, { ok: true, points: p.points + n, left: TORCH_BURNS }];
	}

	/** One of six ready-made messages - there is no free text on purpose */
	signal(me, body) {
		const f = this.friend(me, body);
		if (!f) return [404, { error: "no_such_code" }];
		if (!this.allow("signal " + me.id + " " + f[0].id, 3, 1 / 60)) return [429, { error: "slow_down" }];
		this.tell(f[0].id, me.id, "signal", whole(body.n, 0, 5));
		return [200, { ok: true }];
	}

	/** The team you leave behind: friends fight against it whenever they like */
	army(me, body) {
		if (!Array.isArray(body.army) || body.army.length === 0 || body.army.length > MAX_ARMY) return [400, { error: "army" }];
		const list = body.army.map((u) => clean_unit(u, true));
		if (list.some((u) => u === null)) return [400, { error: "army" }];
		if (new Set(list.map((u) => u.cell.join(","))).size !== list.length) return [400, { error: "army" }];
		this.sql.exec("UPDATE players SET army = ?, army_at = ? WHERE id = ?", JSON.stringify(list), now(), me.id);
		return [200, { ok: true }];
	}

	get_army(me, body) {
		const f = this.friend(me, body);
		if (!f) return [404, { error: "no_such_code" }];
		if (!f[0].army_at) return [404, { error: "no_army" }];
		return [200, { name: f[0].name, code: f[0].code, freed: f[0].freed, army: JSON.parse(f[0].army) }];
	}

	/** The end of a friendly fight. The first one against each friend every day counts for the friendship and pays */
	duel(me, body) {
		const f = this.friend(me, body);
		if (!f) return [404, { error: "no_such_code" }];
		const [you, p] = f;
		const won = body.won === true;
		const today = day();
		const old = this.one("SELECT * FROM duels WHERE src = ? AND dst = ? AND day = ?", me.id, you.id, today);
		if (old && old.wins + old.losses >= 200) return [429, { error: "slow_down" }];
		this.sql.exec(`INSERT INTO duels (src, dst, day, wins, losses) VALUES (?1, ?2, ?3, ?4, ?5)
			ON CONFLICT (src, dst, day) DO UPDATE SET wins = wins + ?4, losses = losses + ?5`, me.id, you.id, today, won ? 1 : 0, won ? 0 : 1);
		this.sql.exec("DELETE FROM duels WHERE src = ? AND day < ?", me.id, today - 30);
		const first = !old;
		const first_win = won && (!old || old.wins === 0);
		if (first) this.points(p, 1);
		// (one message per fight and day would be too many: only the first fight and the first win are told)
		if (first || first_win) this.tell(you.id, me.id, "duel", won ? 1 : 0);
		return [200, { ok: true, first, first_win, points: p.points + (first ? 1 : 0) }];
	}

	/** Deletes everything about this player */
	leave(me) {
		for (const q of ["DELETE FROM friends WHERE a = ?1 OR b = ?1", "DELETE FROM torches WHERE src = ?1 OR dst = ?1",
			"DELETE FROM events WHERE src = ?1 OR dst = ?1", "DELETE FROM duels WHERE src = ?1 OR dst = ?1", "DELETE FROM players WHERE id = ?1"]) {
			this.sql.exec(q, me.id);
		}
		return [200, { ok: true }];
	}
}
