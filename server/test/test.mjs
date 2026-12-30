// Tests of the radio against a running server:  npm run dev   (in one window)   npm test   (in another)
const URL_ = process.env.RADIO || "http://localhost:8787";
let good = 0, bad = 0;
const ok = (name, cond, more = "") => { cond ? good++ : bad++; if (!cond) console.log("FAIL", name, more); };
async function call(token, op, more = {}) {
	const r = await fetch(URL_ + "/api", { method: "POST", headers: { "content-type": "application/json", ...(token ? { authorization: "Bearer " + token } : {}) }, body: JSON.stringify({ op, ...more }) });
	let d = null; try { d = await r.json(); } catch {}
	return { s: r.status, ...d };
}
const unit = (o = {}) => ({ id: 3, name: "Zib", species: ["pebble", "glacia"], lvl: 4, parts: { body: "capybara*0.8", head: "x'; DROP", evil: "y" }, traits: ["storm"], ...o });

const a = await call("", "join", { name: "  Emil <b>x</b>  " });
ok("join", a.s === 200 && /^[A-Z2-9]{8}$/.test(a.code) && a.token.length === 64, JSON.stringify(a));
ok("name is cleaned", a.name === "Emil bxb", a.name);
const b = await call("", "join", { name: "Юрий" }), c = await call("", "join", { name: "Kai" });
ok("cyrillic name", b.name === "Юрий");
ok("name too short", (await call("", "join", { name: "!" })).s === 400);
ok("no token", (await call("", "sync")).s === 401);
ok("wrong token", (await call("0".repeat(64), "sync")).s === 401);
ok("unknown op", (await call(a.token, "constructor")).s === 400);
ok("unknown op 2", (await call(a.token, "__proto__")).s === 400);

// friends
ok("own code", (await call(a.token, "add", { code: a.code })).error === "you");
ok("no such code", (await call(a.token, "add", { code: "ZZZZZZZZ" })).s === 404);
ok("torch for a stranger", (await call(a.token, "torch", { code: b.code })).s === 404);
ok("army of a stranger", (await call(a.token, "get_army", { code: b.code })).s === 404);
let r = await call(a.token, "add", { code: b.code.slice(0, 4).toLowerCase() + "-" + b.code.slice(4) });
ok("ask", r.s === 200 && r.friends === false, JSON.stringify(r));
ok("ask twice", (await call(a.token, "add", { code: b.code })).error === "waiting");
ok("not friends yet", (await call(a.token, "torch", { code: b.code })).s === 404);
ok("cannot accept own question", (await call(a.token, "answer", { code: b.code, yes: true })).s === 404);
let sb = await call(b.token, "sync", { me: { name: "Юрий", freed: 3, crew: 7, face: unit() } });
ok("the question arrives", sb.asks.length === 1 && sb.asks[0].code === a.code && sb.events[0].kind === "ask", JSON.stringify(sb));
ok("accept", (await call(b.token, "answer", { code: a.code, yes: true })).friends === true);
let sa = await call(a.token, "sync", { me: { name: "Emil", freed: 5, crew: 12, face: unit({ evil: "x", name: "A".repeat(80) }) } });
ok("friends", sa.friends.length === 1 && sa.friends[0].name === "Юрий" && sa.friends[0].freed === 3 && sa.friends[0].crew === 7, JSON.stringify(sa));
ok("parts", JSON.stringify(sa.friends[0].face.parts) === '{"body":"capybara*0.8","head":"x","wings":"","tail":""}', JSON.stringify(sa.friends[0].face));
ok("face", sa.friends[0].face.species.join() === "pebble,glacia" && sa.friends[0].face.evil === undefined);
r = await call(c.token, "add", { code: a.code }); await call(a.token, "add", { code: c.code });
ok("both asked = friends", (await call(a.token, "sync")).friends.length === 2);

// torches
r = await call(a.token, "torch", { code: b.code });
ok("torch", r.s === 200 && r.points === 1 && r.left === 86400, JSON.stringify(r));
ok("torch still burns", (await call(a.token, "torch", { code: b.code })).error === "burning");
r = await call(b.token, "torch", { code: a.code });
ok("both torches: two points", r.points === 3, JSON.stringify(r));
sb = await call(b.token, "sync");
ok("torch on b", sb.torches.length === 1 && sb.torches[0].name === "Emil" && sb.torches[0].left > 86000, JSON.stringify(sb.torches));
ok("lit by b", sb.friends[0].lit > 86000 && sb.friends[0].points === 3);

// messages
ok("signal", (await call(a.token, "signal", { code: b.code, n: 99 })).s === 200);
sb = await call(b.token, "sync");
const last = sb.events.at(-1);
ok("signal arrives, number kept in range", last.kind === "signal" && last.n === 5, JSON.stringify(last));
ok("events are kept until confirmed", (await call(b.token, "sync")).events.length === sb.events.length);
ok("confirmed events are gone", (await call(b.token, "sync", { got: last.id })).events.length === 0);
let slow = 0; for (let i = 0; i < 5; i++) if ((await call(a.token, "signal", { code: b.code, n: 1 })).s === 429) slow++;
ok("signals are slowed down", slow >= 2, slow);

// armies and fights
ok("no army yet", (await call(a.token, "get_army", { code: b.code })).error === "no_army");
ok("empty army", (await call(b.token, "army", { army: [] })).s === 400);
ok("six is too many", (await call(b.token, "army", { army: Array(6).fill(unit({ cell: [1, 5] })) })).s === 400);
ok("two on one hex", (await call(b.token, "army", { army: [unit({ cell: [1, 5] }), unit({ cell: [1, 5] })] })).s === 400);
ok("rubbish army", (await call(b.token, "army", { army: [null] })).s === 400 && (await call(b.token, "army", { army: "x" })).s === 400);
ok("army", (await call(b.token, "army", { army: [unit({ cell: [1, 5] }), unit({ cell: [99, -4], lvl: 1e9 })] })).s === 200);
r = await call(a.token, "get_army", { code: b.code });
ok("army arrives cleaned", r.army.length === 2 && r.army[1].cell.join() === "7,0" && r.army[1].lvl === 50, JSON.stringify(r));
r = await call(a.token, "duel", { code: b.code, won: false });
ok("first fight", r.first && !r.first_win && r.points === 4, JSON.stringify(r));
r = await call(a.token, "duel", { code: b.code, won: true });
ok("first win", !r.first && r.first_win && r.points === 4);
r = await call(a.token, "duel", { code: b.code, won: true });
ok("second win pays nothing", !r.first && !r.first_win);
sa = await call(a.token, "sync"); sb = await call(b.token, "sync");
ok("week", sa.friends.find((f) => f.code === b.code).wins === 2 && sb.friends[0].losses === 2, JSON.stringify(sb.friends));
ok("duel events: one lost, one won", sb.events.filter((e) => e.kind === "duel").map((e) => e.n).join() === "0,1", JSON.stringify(sb.events));

// bad requests
ok("too big", (await call(a.token, "sync", { x: "y".repeat(20000) })).s === 413);
const raw = await fetch(URL_ + "/api", { method: "POST", body: "{nope" }); ok("bad json", raw.status === 400);
const arr = await fetch(URL_ + "/api", { method: "POST", body: "[]" }); ok("array", arr.status === 400);
ok("sql stays data", (await call(a.token, "add", { code: "' OR 1=1 --" })).s === 404);
ok("wrong types", (await call(a.token, "sync", { me: { name: {}, freed: "a", crew: [], face: 7 }, got: "z" })).s === 200);

// leaving
ok("remove", (await call(a.token, "remove", { code: c.code })).s === 200 && (await call(c.token, "sync")).friends.length === 0);
ok("leave", (await call(b.token, "leave")).s === 200);
ok("gone", (await call(b.token, "sync")).s === 401);
sa = await call(a.token, "sync");
ok("nothing left of them", sa.friends.length === 0 && sa.torches.length === 0, JSON.stringify(sa));
let fast = 0; for (let i = 0; i < 70; i++) if ((await call(c.token, "sync")).s === 429) fast++;
ok("too many requests are refused", fast > 5, fast);
console.log(`${good} passed, ${bad} failed`);
process.exit(bad ? 1 : 0);
