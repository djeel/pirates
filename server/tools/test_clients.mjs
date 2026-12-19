// Deux clients WebSocket independants (implementation Node, proche de
// celle d un navigateur) contre le relais Rust lance a part.
// Usage : PORT=9001 cargo run --release, puis node tools/test_clients.mjs
// Variables : RELAY_URL (defaut ws://127.0.0.1:9001), POSITIONS (defaut 200)

const url = process.env.RELAY_URL || "ws://127.0.0.1:9001";
const positions = Number(process.env.POSITIONS || 200);

function client(name) {
  const ws = new WebSocket(url);
  const waiters = [];
  const inbox = [];
  ws.addEventListener("message", (event) => {
    const msg = JSON.parse(event.data);
    const i = waiters.findIndex((w) => w.type === msg.type);
    if (i >= 0) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  return {
    ws,
    name,
    open: () =>
      new Promise((resolve, reject) => {
        ws.addEventListener("open", resolve, { once: true });
        ws.addEventListener("error", reject, { once: true });
      }),
    send: (msg) => ws.send(JSON.stringify(msg)),
    waitFor: (type, timeoutMs = 5000) => {
      const i = inbox.findIndex((m) => m.type === type);
      if (i >= 0) return Promise.resolve(inbox.splice(i, 1)[0]);
      return new Promise((resolve, reject) => {
        const timer = setTimeout(
          () => reject(new Error(`${name} timeout en attendant ${type}`)),
          timeoutMs,
        );
        waiters.push({
          type,
          resolve: (msg) => {
            clearTimeout(timer);
            resolve(msg);
          },
        });
      });
    },
  };
}

const alice = client("Alice");
const bob = client("Bob");
await Promise.all([alice.open(), bob.open()]);

alice.send({ type: "join", room: "NODE1234", name: "Alice" });
const welcomeA = await alice.waitFor("welcome");
bob.send({ type: "join", room: "NODE1234", name: "Bob" });
const welcomeB = await bob.waitFor("welcome");
const joined = await alice.waitFor("peer_joined");
console.log(
  `presence ok : Alice slot ${welcomeA.slot}, Bob slot ${welcomeB.slot}, ` +
    `Alice voit arriver ${joined.name}, peers Bob = ${welcomeB.peers.length}`,
);

// Positions Alice vers Bob, comptees une a une.
const started = performance.now();
for (let seq = 0; seq < positions; seq++) {
  alice.send({ type: "position", seq, x: seq * 0.5, y: 2, z: -10, yaw: 0.5 });
}
let received = 0;
for (let expected = 0; expected < positions; expected++) {
  const pos = await bob.waitFor("position");
  if (pos.seq !== expected) {
    throw new Error(`seq attendu ${expected}, recu ${pos.seq}`);
  }
  received++;
}
const elapsedMs = performance.now() - started;
console.log(
  `positions relayees : ${received}/${positions} en ${elapsedMs.toFixed(1)} ms ` +
    `(${(received / (elapsedMs / 1000)).toFixed(0)} msg/s, boucle locale)`,
);

// Chat Bob vers Alice.
bob.send({ type: "chat", text: "A l abordage" });
const chat = await alice.waitFor("chat");
console.log(`chat ok : ${chat.name} dit "${chat.text}"`);

// RTT applicatif : 50 pings, min, moyenne, max.
const rtts = [];
for (let i = 0; i < 50; i++) {
  const t0 = performance.now();
  alice.send({ type: "ping", t: t0 });
  const pong = await alice.waitFor("pong");
  rtts.push(performance.now() - pong.t);
}
rtts.sort((a, b) => a - b);
const avg = rtts.reduce((a, b) => a + b, 0) / rtts.length;
console.log(
  `ping RTT boucle locale, 50 mesures : min ${rtts[0].toFixed(2)} ms, ` +
    `moyenne ${avg.toFixed(2)} ms, max ${rtts[rtts.length - 1].toFixed(2)} ms`,
);

bob.send({ type: "leave" });
const left = await alice.waitFor("peer_left");
console.log(`depart ok : Alice voit partir le slot ${left.slot}`);
alice.ws.close();
bob.ws.close();
console.log("TEST CLIENTS NODE : OK");
