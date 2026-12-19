use futures_util::{SinkExt, StreamExt};
use pirates_relay::{serve, ServerConfig};
use serde_json::{json, Value};
use std::time::{Duration, Instant};
use tokio::net::TcpListener;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::{connect_async, MaybeTlsStream, WebSocketStream};

type Client = WebSocketStream<MaybeTlsStream<tokio::net::TcpStream>>;

async fn start_server() -> String {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(serve(listener, ServerConfig::default()));
    format!("ws://{addr}")
}

async fn connect(url: &str) -> Client {
    let (ws, _) = connect_async(url).await.expect("connexion websocket");
    ws
}

async fn send(client: &mut Client, value: Value) {
    client
        .send(Message::Text(value.to_string().into()))
        .await
        .expect("envoi");
}

/// Lit jusqu au message du type demande, en ignorant les autres types.
/// Echoue apres 5 s pour ne jamais bloquer la suite de tests.
async fn recv_type(client: &mut Client, wanted: &str) -> Value {
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        let remaining = deadline.saturating_duration_since(Instant::now());
        assert!(!remaining.is_zero(), "timeout en attendant {wanted}");
        let frame = tokio::time::timeout(remaining, client.next())
            .await
            .expect("timeout lecture")
            .expect("flux ferme")
            .expect("frame valide");
        if let Message::Text(text) = frame {
            let value: Value = serde_json::from_str(&text).expect("json valide");
            if value.get("type").and_then(Value::as_str) == Some(wanted) {
                return value;
            }
        }
    }
}

#[tokio::test]
async fn deux_clients_presence_position_chat_ping_depart() {
    let url = start_server().await;
    let mut alice = connect(&url).await;
    let mut bob = connect(&url).await;

    send(&mut alice, json!({"type": "join", "room": "TEST1234", "name": "Alice"})).await;
    let welcome_a = recv_type(&mut alice, "welcome").await;
    assert_eq!(welcome_a["slot"], 0);
    assert_eq!(welcome_a["peers"].as_array().unwrap().len(), 1);

    send(&mut bob, json!({"type": "join", "room": "test1234", "name": "Bob"})).await;
    let welcome_b = recv_type(&mut bob, "welcome").await;
    // Code room normalise en majuscules : les deux sont dans la meme room.
    assert_eq!(welcome_b["slot"], 1);
    assert_eq!(welcome_b["peers"].as_array().unwrap().len(), 2);

    let joined = recv_type(&mut alice, "peer_joined").await;
    assert_eq!(joined["name"], "Bob");
    assert_eq!(joined["slot"], 1);

    // 100 positions Alice vers Bob, comptees et verifiees en ordre.
    let started = Instant::now();
    for seq in 0..100u64 {
        send(
            &mut alice,
            json!({
                "type": "position", "seq": seq,
                "x": seq as f64, "y": 2.0, "z": -10.0, "yaw": 0.5
            }),
        )
        .await;
    }
    let mut received = 0u64;
    for expected in 0..100u64 {
        let pos = recv_type(&mut bob, "position").await;
        assert_eq!(pos["seq"], expected);
        assert_eq!(pos["slot"], 0);
        received += 1;
    }
    let elapsed = started.elapsed();
    assert_eq!(received, 100);
    println!(
        "positions relayees : {received} en {:?} ({:.0} msg/s)",
        elapsed,
        received as f64 / elapsed.as_secs_f64()
    );

    // Chat Bob vers Alice.
    send(&mut bob, json!({"type": "chat", "text": "A l abordage"})).await;
    let chat = recv_type(&mut alice, "chat").await;
    assert_eq!(chat["text"], "A l abordage");
    assert_eq!(chat["name"], "Bob");

    // Ping applicatif, echo du t client pour mesurer le RTT cote client.
    send(&mut alice, json!({"type": "ping", "t": 4242})).await;
    let pong = recv_type(&mut alice, "pong").await;
    assert_eq!(pong["t"], 4242);
    assert!(pong["server_ms"].as_u64().unwrap() > 0);

    // Position hors monde bornee par le relais.
    send(
        &mut alice,
        json!({"type": "position", "seq": 999, "x": 99999.0, "y": 2.0, "z": 0.0, "yaw": 0.0}),
    )
    .await;
    let clamped = recv_type(&mut bob, "position").await;
    assert_eq!(clamped["x"], 600.0);

    // Depart propre, notification a l autre client.
    send(&mut bob, json!({"type": "leave"})).await;
    let left = recv_type(&mut alice, "peer_left").await;
    assert_eq!(left["slot"], 1);
}

#[tokio::test]
async fn rooms_isolees_et_join_obligatoire() {
    let url = start_server().await;
    let mut alice = connect(&url).await;
    let mut carol = connect(&url).await;

    send(&mut alice, json!({"type": "join", "room": "AAAAAAAA", "name": "Alice"})).await;
    recv_type(&mut alice, "welcome").await;
    send(&mut carol, json!({"type": "join", "room": "BBBBBBBB", "name": "Carol"})).await;
    recv_type(&mut carol, "welcome").await;

    send(&mut alice, json!({"type": "chat", "text": "secret"})).await;
    // Carol ne doit rien recevoir : timeout court attendu.
    let leaked = tokio::time::timeout(Duration::from_millis(300), carol.next()).await;
    assert!(leaked.is_err(), "message recu dans une autre room");

    // Un client qui ne joint pas recoit une erreur explicite.
    let mut dave = connect(&url).await;
    send(&mut dave, json!({"type": "chat", "text": "salut"})).await;
    let err = recv_type(&mut dave, "error").await;
    assert_eq!(err["code"], "join_required");
}

#[tokio::test]
async fn hote_autoritaire_input_snapshot_signal_promotion() {
    let url = start_server().await;
    let mut host = connect(&url).await;
    let mut guest = connect(&url).await;

    // Premier arrive = hote, second = invite.
    send(&mut host, json!({"type": "join", "room": "HOST1234", "name": "Host"})).await;
    let welcome_h = recv_type(&mut host, "welcome").await;
    assert_eq!(welcome_h["is_host"], true);
    let host_id = welcome_h["id"].as_u64().unwrap();
    assert_eq!(welcome_h["host_id"].as_u64().unwrap(), host_id);

    send(&mut guest, json!({"type": "join", "room": "HOST1234", "name": "Guest"})).await;
    let welcome_g = recv_type(&mut guest, "welcome").await;
    assert_eq!(welcome_g["is_host"], false);
    assert_eq!(welcome_g["host_id"].as_u64().unwrap(), host_id);
    let guest_id = welcome_g["id"].as_u64().unwrap();
    recv_type(&mut host, "peer_joined").await;

    // Input invite vers hote seul, tamponne par le relais.
    send(
        &mut guest,
        json!({"type": "input", "seq": 7, "data": {"throttle": 1, "turn": -1}}),
    )
    .await;
    let input = recv_type(&mut host, "input").await;
    assert_eq!(input["seq"], 7);
    assert_eq!(input["slot"], 1);
    assert_eq!(input["data"]["throttle"], 1);

    // L hote n envoie pas d input, il simule ses propres entrees.
    send(&mut host, json!({"type": "input", "seq": 1, "data": {}})).await;
    let err = recv_type(&mut host, "error").await;
    assert_eq!(err["code"], "input_from_host");

    // Snapshot hote vers invite.
    send(
        &mut host,
        json!({"type": "snapshot", "tick": 42, "data": {"ships": [[10.0, 20.0]]}}),
    )
    .await;
    let snap = recv_type(&mut guest, "snapshot").await;
    assert_eq!(snap["tick"], 42);
    assert_eq!(snap["from"].as_u64().unwrap(), host_id);

    // Un invite ne peut pas diffuser d etat : une seule autorite.
    send(&mut guest, json!({"type": "snapshot", "tick": 43, "data": {}})).await;
    let err = recv_type(&mut guest, "error").await;
    assert_eq!(err["code"], "not_host");

    // Signal cible, base de la signalisation WebRTC, dans la room.
    send(
        &mut guest,
        json!({"type": "signal", "to": host_id, "data": {"kind": "offer", "sdp": "x"}}),
    )
    .await;
    let signal = recv_type(&mut host, "signal").await;
    assert_eq!(signal["from"].as_u64().unwrap(), guest_id);
    assert_eq!(signal["data"]["kind"], "offer");

    // Signal vers un pair absent : erreur explicite, pas de fuite.
    send(&mut guest, json!({"type": "signal", "to": 999999, "data": {}})).await;
    let err = recv_type(&mut guest, "error").await;
    assert_eq!(err["code"], "peer_gone");

    // Depart de l hote : l invite restant est promu et prevenu.
    send(&mut host, json!({"type": "leave"})).await;
    let changed = recv_type(&mut guest, "host_changed").await;
    assert_eq!(changed["host_id"].as_u64().unwrap(), guest_id);
    assert_eq!(changed["slot"], 1);

    // Le promu peut desormais diffuser des snapshots, un troisieme
    // client le voit comme hote des son arrivee.
    let mut third = connect(&url).await;
    send(&mut third, json!({"type": "join", "room": "HOST1234", "name": "Third"})).await;
    let welcome_t = recv_type(&mut third, "welcome").await;
    assert_eq!(welcome_t["is_host"], false);
    assert_eq!(welcome_t["host_id"].as_u64().unwrap(), guest_id);
    send(&mut guest, json!({"type": "snapshot", "tick": 44, "data": {"ships": []}})).await;
    let snap = recv_type(&mut third, "snapshot").await;
    assert_eq!(snap["tick"], 44);
}
