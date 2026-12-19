use pirates_relay::{serve, ServerConfig};
use tokio::net::TcpListener;

#[tokio::main]
async fn main() -> std::io::Result<()> {
    let bind = std::env::var("BIND").unwrap_or_else(|_| "127.0.0.1".to_string());
    let port: u16 = std::env::var("PORT")
        .ok()
        .and_then(|p| p.parse().ok())
        .unwrap_or(9001);
    let listener = TcpListener::bind((bind.as_str(), port)).await?;
    println!("pirates-relay en ecoute sur ws://{bind}:{port}");
    println!("prototype local uniquement : pas de TLS, ne pas exposer tel quel");
    tokio::select! {
        result = serve(listener, ServerConfig::default()) => result,
        _ = tokio::signal::ctrl_c() => {
            println!("arret demande");
            Ok(())
        }
    }
}
