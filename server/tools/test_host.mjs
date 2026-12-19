// Deux clients Node contre le relais Rust : protocole hote autoritaire.
// L'hote simule un navire invite a partir des entrees recues et diffuse
// des snapshots, comme le ferait le client Godot hote. Verifie aussi le
// refus de snapshot d'un invite, le signal cible et la promotion.
// Usage : PORT=9001 cargo run --release, puis node tools/test_host.mjs

const url = process.env.RELAY_URL || "ws://127.0.0.1:9001";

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

function assert(cond, label) {
  if (!cond) throw new Error(`ECHEC : ${label}`);
  console.log(`ok : ${label}`);
}

const host = client("Hote");
const guest = client("Invite");
await Promise.all([host.open(), guest.open()]);

host.send({ type: "join", room: "HOSTNODE", name: "Hote" });
const welcomeH = await host.waitFor("welcome");
assert(welcomeH.is_host === true, "premier arrive = hote");
guest.send({ type: "join", room: "HOSTNODE", name: "Invite" });
const welcomeG = await guest.waitFor("welcome");
assert(welcomeG.is_host === false, "second arrive = invite");
assert(welcomeG.host_id === welcomeH.id, "invite connait l'id de l'hote");
await host.waitFor("peer_joined");

// Simulation cote hote : le navire invite avance selon les entrees.
// 60 entrees avant=1, l'hote applique un pas fixe par entree recue et
// diffuse un snapshot a chaque pas. L'invite ne simule rien.
let shipX = 0;
let snapshotsRecus = 0;
let dernierX = 0;
const simulation = (async () => {
  for (let tick = 1; tick <= 60; tick++) {
    const input = await host.waitFor("input");
    if (input.seq !== tick) throw new Error(`input seq ${tick} attendu, recu ${input.seq}`);
    shipX += input.data.avant * 0.5;
    host.send({ type: "snapshot", tick, data: { navires: [{ x: 0 }, { x: shipX }] } });
  }
})();
const reception = (async () => {
  for (let tick = 1; tick <= 60; tick++) {
    const snap = await guest.waitFor("snapshot");
    if (snap.tick !== tick) throw new Error(`snapshot tick ${tick} attendu, recu ${snap.tick}`);
    dernierX = snap.data.navires[1].x;
    snapshotsRecus++;
  }
})();
for (let seq = 1; seq <= 60; seq++) {
  guest.send({ type: "input", seq, data: { avant: 1, tourne: 0 } });
}
await Promise.all([simulation, reception]);
assert(snapshotsRecus === 60, "60 inputs invite > 60 snapshots hote, en ordre");
assert(dernierX === 30, `navire invite simule par l'hote, x final ${dernierX}`);

// Un invite ne peut pas diffuser d'etat.
guest.send({ type: "snapshot", tick: 999, data: {} });
const err = await guest.waitFor("error");
assert(err.code === "not_host", "snapshot d'invite refuse (not_host)");

// Signal cible, base signalisation WebRTC.
guest.send({ type: "signal", to: welcomeH.id, data: { kind: "offer", sdp: "demo" } });
const signal = await host.waitFor("signal");
assert(signal.from === welcomeG.id && signal.data.kind === "offer", "signal cible recu par l'hote");

// Depart de l'hote : promotion de l'invite, qui peut alors diffuser.
host.send({ type: "leave" });
const changed = await guest.waitFor("host_changed");
assert(changed.host_id === welcomeG.id, "invite promu hote apres depart de l'hote");

const third = client("Troisieme");
await third.open();
third.send({ type: "join", room: "HOSTNODE", name: "Troisieme" });
const welcomeT = await third.waitFor("welcome");
assert(welcomeT.host_id === welcomeG.id, "nouveau venu voit le promu comme hote");
guest.send({ type: "snapshot", tick: 61, data: { navires: [{ x: 0 }, { x: dernierX }] } });
const snap = await third.waitFor("snapshot");
assert(snap.tick === 61, "snapshot du promu recu par le nouveau venu");

guest.ws.close();
third.ws.close();
console.log("TEST HOTE NODE : OK");
