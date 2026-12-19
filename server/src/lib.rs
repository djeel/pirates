//! Prototype de relais WebSocket pour Pirates.
//!
//! But : prouver le transport et le protocole minimal (join, presence,
//! position, chat, ping) entre deux clients reels, plus le protocole
//! hote autoritaire sans serveur de partie dedie : le premier client
//! d une room est hote, les invites lui envoient leurs entrees
//! (input), lui seul diffuse l etat (snapshot), et un message signal
//! cible permet la signalisation WebRTC si cette voie est retenue un
//! jour. Ce relais ne simule rien, ne valide aucun tir et n est
//! branche dans aucun client du jeu. Voir docs/MULTIJOUEUR.md.

use futures_util::{SinkExt, StreamExt};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{mpsc, Mutex};
use tokio_tungstenite::tungstenite::protocol::WebSocketConfig;
use tokio_tungstenite::tungstenite::Message;

#[derive(Debug, Clone)]
pub struct ServerConfig {
    pub max_clients_per_room: usize,
    pub max_rooms: usize,
    pub max_clients: usize,
    pub max_message_bytes: usize,
    pub max_messages_per_second: u32,
    pub join_timeout: Duration,
}

impl Default for ServerConfig {
    fn default() -> Self {
        Self {
            // 6 navires jouables, marge pour spectateurs et tests.
            max_clients_per_room: 12,
            max_rooms: 256,
            max_clients: 1024,
            max_message_bytes: 16 * 1024,
            // Position visee a 20 Hz, marge large, coupe les floods grossiers.
            max_messages_per_second: 300,
            join_timeout: Duration::from_secs(10),
        }
    }
}

#[derive(Default)]
pub struct Stats {
    pub connections: AtomicU64,
    pub joins: AtomicU64,
    pub positions_relayed: AtomicU64,
    pub inputs_relayed: AtomicU64,
    pub snapshots_relayed: AtomicU64,
    pub signals_relayed: AtomicU64,
    pub chats_relayed: AtomicU64,
    pub pings: AtomicU64,
    pub rejected: AtomicU64,
}

struct ClientInfo {
    name: String,
    slot: usize,
    tx: mpsc::UnboundedSender<Message>,
}

#[derive(Default)]
struct Room {
    clients: HashMap<u64, ClientInfo>,
    /// Hote autoritaire de la room : premier client arrive, puis le
    /// plus petit slot restant si l hote part. Le relais ne transfere
    /// aucun etat de partie lors d une promotion, c est au client
    /// promu de repartir du dernier snapshot recu.
    host_id: Option<u64>,
}

struct State {
    config: ServerConfig,
    rooms: Mutex<HashMap<String, Room>>,
    next_id: AtomicU64,
    connected: AtomicUsize,
    pub stats: Stats,
}

fn server_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

fn sanitize_room(raw: &str) -> Option<String> {
    let room = raw.trim().to_ascii_uppercase();
    // 8 caracteres minimum : le code de room est le seul secret
    // d une partie privee, un code court s enumere. Le client doit
    // generer le code, pas le laisser choisir a l humain.
    if room.len() < 8 || room.len() > 16 {
        return None;
    }
    if room
        .chars()
        .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        Some(room)
    } else {
        None
    }
}

fn sanitize_name(raw: &str) -> String {
    let name: String = raw
        .trim()
        .chars()
        .filter(|c| !c.is_control())
        .take(24)
        .collect();
    if name.is_empty() {
        "Pirate".to_string()
    } else {
        name
    }
}

fn finite_clamped(value: &Value, min: f64, max: f64) -> Option<f64> {
    let n = value.as_f64()?;
    if n.is_finite() {
        Some(n.clamp(min, max))
    } else {
        None
    }
}

async fn broadcast(state: &State, room: &str, except: Option<u64>, text: String) {
    let targets: Vec<(u64, mpsc::UnboundedSender<Message>)> = {
        let rooms = state.rooms.lock().await;
        match rooms.get(room) {
            Some(r) => r
                .clients
                .iter()
                .filter(|(id, _)| Some(**id) != except)
                .map(|(id, c)| (*id, c.tx.clone()))
                .collect(),
            None => Vec::new(),
        }
    };
    for (_, tx) in targets {
        // Un destinataire mort sera nettoye par sa propre tache de lecture.
        let _ = tx.send(Message::Text(text.clone().into()));
    }
}

/// Envoie un message a un seul client de la room. Retourne false si
/// le destinataire n est pas (ou plus) dans la room.
async fn send_to(state: &State, room: &str, target: u64, text: String) -> bool {
    let tx = {
        let rooms = state.rooms.lock().await;
        rooms
            .get(room)
            .and_then(|r| r.clients.get(&target))
            .map(|c| c.tx.clone())
    };
    match tx {
        Some(tx) => tx.send(Message::Text(text.into())).is_ok(),
        None => false,
    }
}

/// Hote actuel de la room, si elle existe et n est pas vide.
async fn room_host(state: &State, room: &str) -> Option<u64> {
    let rooms = state.rooms.lock().await;
    rooms.get(room).and_then(|r| r.host_id)
}

fn error_message(code: &str) -> String {
    json!({"type": "error", "code": code}).to_string()
}


/// Ferme proprement le canal d ecriture : laisse partir les derniers
/// messages (erreur, close) avant de couper la socket.
async fn close_writer(
    tx: mpsc::UnboundedSender<Message>,
    writer: tokio::task::JoinHandle<()>,
) {
    let _ = tx.send(Message::Close(None));
    drop(tx);
    let mut writer = writer;
    if tokio::time::timeout(Duration::from_millis(500), &mut writer)
        .await
        .is_err()
    {
        writer.abort();
    }
}

/// Sert jusqu a ce que le listener echoue. Chaque connexion vit dans sa
/// propre tache Tokio, les rooms sont protegees par un mutex court.
pub async fn serve(listener: TcpListener, config: ServerConfig) -> std::io::Result<()> {
    let state = Arc::new(State {
        config,
        rooms: Mutex::new(HashMap::new()),
        next_id: AtomicU64::new(1),
        connected: AtomicUsize::new(0),
        stats: Stats::default(),
    });
    loop {
        let (stream, _addr) = listener.accept().await?;
        // Petits messages frequents : Nagle ajouterait de la latence.
        let _ = stream.set_nodelay(true);
        if state.connected.load(Ordering::Relaxed) >= state.config.max_clients {
            state.stats.rejected.fetch_add(1, Ordering::Relaxed);
            drop(stream);
            continue;
        }
        state.connected.fetch_add(1, Ordering::Relaxed);
        state.stats.connections.fetch_add(1, Ordering::Relaxed);
        let state = Arc::clone(&state);
        tokio::spawn(async move {
            handle_client(stream, Arc::clone(&state)).await;
            state.connected.fetch_sub(1, Ordering::Relaxed);
        });
    }
}

async fn handle_client(stream: TcpStream, state: Arc<State>) {
    let mut ws_config = WebSocketConfig::default();
    ws_config.max_message_size = Some(state.config.max_message_bytes);
    ws_config.max_frame_size = Some(state.config.max_message_bytes);
    let ws = match tokio_tungstenite::accept_async_with_config(stream, Some(ws_config)).await {
        Ok(ws) => ws,
        Err(_) => {
            state.stats.rejected.fetch_add(1, Ordering::Relaxed);
            return;
        }
    };
    let (mut sink, mut stream) = ws.split();
    let (tx, mut rx) = mpsc::unbounded_channel::<Message>();
    let writer = tokio::spawn(async move {
        while let Some(msg) = rx.recv().await {
            if sink.send(msg).await.is_err() {
                break;
            }
        }
    });

    let id = state.next_id.fetch_add(1, Ordering::Relaxed);

    // Premier message obligatoire : join, avec delai.
    let join_value = tokio::time::timeout(state.config.join_timeout, async {
        while let Some(frame) = stream.next().await {
            match frame {
                Ok(Message::Text(text)) => {
                    return serde_json::from_str::<Value>(&text).ok();
                }
                Ok(Message::Ping(payload)) => {
                    let _ = tx.send(Message::Pong(payload));
                }
                Ok(Message::Close(_)) | Err(_) => return None,
                _ => {}
            }
        }
        None
    })
    .await
    .ok()
    .flatten();

    let Some(join) = join_value else {
        let _ = tx.send(Message::Text(error_message("join_timeout").into()));
        close_writer(tx, writer).await;
        return;
    };
    if join.get("type").and_then(Value::as_str) != Some("join") {
        let _ = tx.send(Message::Text(error_message("join_required").into()));
        close_writer(tx, writer).await;
        return;
    }
    let Some(room_name) = join
        .get("room")
        .and_then(Value::as_str)
        .and_then(sanitize_room)
    else {
        let _ = tx.send(Message::Text(error_message("bad_room").into()));
        close_writer(tx, writer).await;
        return;
    };
    let name = sanitize_name(join.get("name").and_then(Value::as_str).unwrap_or(""));

    // Inscription dans la room, slot libre le plus bas. Le premier
    // client d une room neuve en devient l hote autoritaire.
    let (slot, peers, host_id) = {
        let mut rooms = state.rooms.lock().await;
        if !rooms.contains_key(&room_name) && rooms.len() >= state.config.max_rooms {
            let _ = tx.send(Message::Text(error_message("too_many_rooms").into()));
            close_writer(tx, writer).await;
            return;
        }
        let room = rooms.entry(room_name.clone()).or_default();
        if room.clients.len() >= state.config.max_clients_per_room {
            let _ = tx.send(Message::Text(error_message("room_full").into()));
            close_writer(tx, writer).await;
            return;
        }
        let used: Vec<usize> = room.clients.values().map(|c| c.slot).collect();
        let slot = (0..state.config.max_clients_per_room)
            .find(|s| !used.contains(s))
            .unwrap_or(0);
        room.clients.insert(
            id,
            ClientInfo {
                name: name.clone(),
                slot,
                tx: tx.clone(),
            },
        );
        if room.host_id.is_none() {
            room.host_id = Some(id);
        }
        let host_id = room.host_id.unwrap_or(id);
        let peers: Vec<Value> = room
            .clients
            .iter()
            .map(|(pid, c)| {
                json!({"id": pid, "name": c.name, "slot": c.slot, "host": *pid == host_id})
            })
            .collect();
        (slot, peers, host_id)
    };
    state.stats.joins.fetch_add(1, Ordering::Relaxed);
    let _ = tx.send(Message::Text(
        json!({
            "type": "welcome",
            "id": id,
            "slot": slot,
            "room": room_name,
            "host_id": host_id,
            "is_host": host_id == id,
            "peers": peers,
            "server_ms": server_ms(),
        })
        .to_string()
        .into(),
    ));
    broadcast(
        &state,
        &room_name,
        Some(id),
        json!({"type": "peer_joined", "id": id, "name": name, "slot": slot, "host_id": host_id})
            .to_string(),
    )
    .await;
    println!("join id={id} slot={slot} room={room_name} name={name} host={}", host_id == id);

    // Boucle de lecture, limite de debit par fenetre d une seconde.
    let mut window_start = Instant::now();
    let mut window_count: u32 = 0;
    while let Some(frame) = stream.next().await {
        let msg = match frame {
            Ok(m) => m,
            Err(_) => break,
        };
        match msg {
            Message::Ping(payload) => {
                let _ = tx.send(Message::Pong(payload));
            }
            Message::Close(_) => break,
            Message::Text(text) => {
                if window_start.elapsed() >= Duration::from_secs(1) {
                    window_start = Instant::now();
                    window_count = 0;
                }
                window_count += 1;
                if window_count > state.config.max_messages_per_second {
                    state.stats.rejected.fetch_add(1, Ordering::Relaxed);
                    let _ = tx.send(Message::Text(error_message("rate_limited").into()));
                    break;
                }
                let Ok(value) = serde_json::from_str::<Value>(&text) else {
                    let _ = tx.send(Message::Text(error_message("bad_json").into()));
                    continue;
                };
                match value.get("type").and_then(Value::as_str) {
                    Some("position") => {
                        // Bornes du monde actuel : WORLD = 520 dans main.gd,
                        // marge prise a 600. Un client ne peut pas teleporter
                        // hors carte via le relais, mais il peut encore mentir
                        // dans la carte : c est le probleme d autorite, pas
                        // du transport.
                        let parsed = (
                            value.get("seq").and_then(Value::as_u64),
                            value.get("x").and_then(|v| finite_clamped(v, -600.0, 600.0)),
                            value.get("y").and_then(|v| finite_clamped(v, -10.0, 80.0)),
                            value.get("z").and_then(|v| finite_clamped(v, -600.0, 600.0)),
                            value
                                .get("yaw")
                                .and_then(|v| finite_clamped(v, -3.2, 3.2)),
                        );
                        if let (Some(seq), Some(x), Some(y), Some(z), Some(yaw)) = parsed {
                            state.stats.positions_relayed.fetch_add(1, Ordering::Relaxed);
                            broadcast(
                                &state,
                                &room_name,
                                Some(id),
                                json!({
                                    "type": "position",
                                    "from": id,
                                    "slot": slot,
                                    "seq": seq,
                                    "x": x, "y": y, "z": z, "yaw": yaw,
                                    "server_ms": server_ms(),
                                })
                                .to_string(),
                            )
                            .await;
                        } else {
                            let _ = tx.send(Message::Text(error_message("bad_position").into()));
                        }
                    }
                    // Entrees d un invite, relayees a l hote seul. Le
                    // contenu data est opaque pour le relais (borne par
                    // la taille maximale de message), c est l hote qui
                    // valide et simule. L hote n envoie pas d input, il
                    // simule directement ses propres entrees.
                    Some("input") => {
                        let seq = value.get("seq").and_then(Value::as_u64);
                        let data = value.get("data").filter(|d| d.is_object());
                        match (seq, data, room_host(&state, &room_name).await) {
                            (Some(seq), Some(data), Some(host)) if host != id => {
                                let text = json!({
                                    "type": "input",
                                    "from": id,
                                    "slot": slot,
                                    "seq": seq,
                                    "data": data,
                                    "server_ms": server_ms(),
                                })
                                .to_string();
                                if send_to(&state, &room_name, host, text).await {
                                    state.stats.inputs_relayed.fetch_add(1, Ordering::Relaxed);
                                } else {
                                    let _ = tx.send(Message::Text(
                                        error_message("host_gone").into(),
                                    ));
                                }
                            }
                            (Some(_), Some(_), Some(_)) => {
                                let _ = tx.send(Message::Text(
                                    error_message("input_from_host").into(),
                                ));
                            }
                            _ => {
                                let _ = tx.send(Message::Text(
                                    error_message("bad_input").into(),
                                ));
                            }
                        }
                    }
                    // Etat de partie diffuse par l hote seul, a tous les
                    // autres clients de la room. Un invite qui tente de
                    // diffuser un snapshot recoit une erreur explicite :
                    // une seule autorite par room, sinon les etats se
                    // contredisent.
                    Some("snapshot") => {
                        let tick = value.get("tick").and_then(Value::as_u64);
                        let data = value.get("data").filter(|d| d.is_object());
                        match (tick, data, room_host(&state, &room_name).await) {
                            (Some(tick), Some(data), Some(host)) if host == id => {
                                state.stats.snapshots_relayed.fetch_add(1, Ordering::Relaxed);
                                broadcast(
                                    &state,
                                    &room_name,
                                    Some(id),
                                    json!({
                                        "type": "snapshot",
                                        "from": id,
                                        "tick": tick,
                                        "data": data,
                                        "server_ms": server_ms(),
                                    })
                                    .to_string(),
                                )
                                .await;
                            }
                            (Some(_), Some(_), Some(_)) => {
                                let _ = tx.send(Message::Text(
                                    error_message("not_host").into(),
                                ));
                            }
                            _ => {
                                let _ = tx.send(Message::Text(
                                    error_message("bad_snapshot").into(),
                                ));
                            }
                        }
                    }
                    // Signalisation ciblee, pour WebRTC (offre, reponse,
                    // candidats ICE) ou tout echange pair a pair. Le
                    // relais ne lit pas data, il verifie seulement que
                    // le destinataire est dans la meme room.
                    Some("signal") => {
                        let to = value.get("to").and_then(Value::as_u64);
                        let data = value.get("data").filter(|d| !d.is_null());
                        match (to, data) {
                            (Some(to), Some(data)) if to != id => {
                                let text = json!({
                                    "type": "signal",
                                    "from": id,
                                    "slot": slot,
                                    "data": data,
                                    "server_ms": server_ms(),
                                })
                                .to_string();
                                if send_to(&state, &room_name, to, text).await {
                                    state.stats.signals_relayed.fetch_add(1, Ordering::Relaxed);
                                } else {
                                    let _ = tx.send(Message::Text(
                                        error_message("peer_gone").into(),
                                    ));
                                }
                            }
                            _ => {
                                let _ = tx.send(Message::Text(
                                    error_message("bad_signal").into(),
                                ));
                            }
                        }
                    }
                    Some("chat") => {
                        let text: String = value
                            .get("text")
                            .and_then(Value::as_str)
                            .unwrap_or("")
                            .chars()
                            .filter(|c| !c.is_control())
                            .take(240)
                            .collect();
                        if !text.trim().is_empty() {
                            state.stats.chats_relayed.fetch_add(1, Ordering::Relaxed);
                            broadcast(
                                &state,
                                &room_name,
                                Some(id),
                                json!({
                                    "type": "chat",
                                    "from": id,
                                    "name": name,
                                    "text": text,
                                    "server_ms": server_ms(),
                                })
                                .to_string(),
                            )
                            .await;
                        }
                    }
                    Some("ping") => {
                        state.stats.pings.fetch_add(1, Ordering::Relaxed);
                        let t = value.get("t").cloned().unwrap_or(Value::Null);
                        let _ = tx.send(Message::Text(
                            json!({"type": "pong", "t": t, "server_ms": server_ms()})
                                .to_string()
                                .into(),
                        ));
                    }
                    Some("leave") => break,
                    _ => {
                        let _ = tx.send(Message::Text(error_message("unknown_type").into()));
                    }
                }
            }
            _ => {}
        }
    }

    // Sortie : retrait, notification, suppression des rooms vides.
    // Si l hote part et qu il reste des clients, le plus petit slot
    // restant est promu hote et tout le monde est prevenu. Aucun etat
    // n est transfere par le relais : le promu repart du dernier
    // snapshot qu il a recu, ou la partie s arrete proprement cote
    // client. C est la limite assumee de l autorite hote.
    let promoted: Option<(u64, usize)> = {
        let mut rooms = state.rooms.lock().await;
        let mut promoted = None;
        if let Some(room) = rooms.get_mut(&room_name) {
            room.clients.remove(&id);
            if room.clients.is_empty() {
                rooms.remove(&room_name);
            } else if room.host_id == Some(id) {
                let (new_host, new_slot) = room
                    .clients
                    .iter()
                    .min_by_key(|(_, c)| c.slot)
                    .map(|(pid, c)| (*pid, c.slot))
                    .unwrap();
                room.host_id = Some(new_host);
                promoted = Some((new_host, new_slot));
            }
        }
        promoted
    };
    broadcast(
        &state,
        &room_name,
        Some(id),
        json!({"type": "peer_left", "id": id, "slot": slot}).to_string(),
    )
    .await;
    if let Some((new_host, new_slot)) = promoted {
        broadcast(
            &state,
            &room_name,
            None,
            json!({
                "type": "host_changed",
                "host_id": new_host,
                "slot": new_slot,
                "server_ms": server_ms(),
            })
            .to_string(),
        )
        .await;
        println!("host_changed room={room_name} host_id={new_host} slot={new_slot}");
    }
    println!("leave id={id} slot={slot} room={room_name}");
    close_writer(tx, writer).await;
}
