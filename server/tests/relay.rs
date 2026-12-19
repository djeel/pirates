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

    send(&mut alice, json!({"type": "join", "room": "TEST1", "name": "Alice"})).await;
    let welcome_a = recv_type(&mut alice, "welcome").await;
    assert_eq!(welcome_a["slot"], 0);
    assert_eq!(welcome_a["peers"].as_array().unwrap().len(), 1);

    send(&mut bob, json!({"type": "join", "room": "test1", "name": "Bob"})).await;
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

    send(&mut alice, json!({"type": "join", "room": "AAAA", "name": "Alice"})).await;
    recv_type(&mut alice, "welcome").await;
    send(&mut carol, json!({"type": "join", "room": "BBBB", "name": "Carol"})).await;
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
