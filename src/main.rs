use axum::{
    extract::State,
    http::StatusCode,
    response::Json,
    routing::post,
    Router,
};
use clap::Parser;
use serde::{Deserialize, Serialize};
use std::process::Command;
use std::sync::Arc;
use tokio::net::TcpListener;
use tower_http::cors::CorsLayer;
use tracing::{error, info};
use tracing_subscriber::fmt::init;

#[derive(Parser, Debug)]
#[command(author, version, about, long_about = None)]
struct Args {
    #[arg(long, default_value = "localhost")]
    hostname: String,

    #[arg(long, default_value = "3000")]
    port: u16,

    #[arg(long, help = "Command to execute for notifications")]
    notify_cmd: String,

    #[arg(long, default_value = "localhost:8780", help = "Gotify server host")]
    gotify_host: String,
}

#[derive(Deserialize)]
struct NotificationRequest {
    message: String,
    title: Option<String>,
}

#[derive(Deserialize)]
struct GotifyRequest {
    message: String,
    title: Option<String>,
    priority: Option<u8>,
}

#[derive(Serialize)]
struct NotificationResponse {
    success: bool,
    message: String,
}

struct AppState {
    notify_cmd: String,
    gotify_token: String,
    gotify_host: String,
}

async fn notify_handler(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<NotificationRequest>,
) -> Result<Json<NotificationResponse>, StatusCode> {
    let title = payload.title.unwrap_or_else(|| "Notification".to_string());
    
    info!("Received notification: title='{}', message='{}'", title, payload.message);

    match execute_notify_command(&state.notify_cmd, &title, &payload.message).await {
        Ok(_) => {
            info!("Notification sent successfully");
            Ok(Json(NotificationResponse {
                success: true,
                message: "Notification sent successfully".to_string(),
            }))
        }
        Err(e) => {
            error!("Failed to send notification: {}", e);
            Err(StatusCode::INTERNAL_SERVER_ERROR)
        }
    }
}

async fn gotify_handler(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<GotifyRequest>,
) -> Result<Json<NotificationResponse>, StatusCode> {
    let token = &state.gotify_token;

    let base_title = payload.title.unwrap_or_else(|| "Notification".to_string());
    let hostname = get_short_hostname();
    let title = format!("{}: {}", hostname, base_title);
    let priority = payload.priority.unwrap_or(5);
    
    info!("Sending gotify notification: title='{}', message='{}', priority={}", title, payload.message, priority);

    let client = reqwest::Client::new();
    let form = reqwest::multipart::Form::new()
        .text("title", title)
        .text("message", payload.message)
        .text("priority", priority.to_string());

    let url = format!("http://{}/message?token={}", state.gotify_host, token);
    
    match client.post(&url).multipart(form).send().await {
        Ok(response) => {
            if response.status().is_success() {
                info!("Gotify notification sent successfully");
                Ok(Json(NotificationResponse {
                    success: true,
                    message: "Gotify notification sent successfully".to_string(),
                }))
            } else {
                error!("Gotify server responded with status: {}", response.status());
                Err(StatusCode::INTERNAL_SERVER_ERROR)
            }
        }
        Err(e) => {
            error!("Failed to send gotify notification: {}", e);
            Err(StatusCode::INTERNAL_SERVER_ERROR)
        }
    }
}

fn get_short_hostname() -> String {
    match Command::new("hostname").arg("-s").output() {
        Ok(output) if output.status.success() => {
            String::from_utf8_lossy(&output.stdout).trim().to_string()
        }
        _ => "unknown".to_string()
    }
}

async fn execute_notify_command(cmd: &str, title: &str, message: &str) -> Result<(), Box<dyn std::error::Error>> {
    let mut command = Command::new("sh");
    command.arg("-c").arg(cmd);
    command.env("NOTIFY_TITLE", title);
    command.env("NOTIFY_MESSAGE", message);

    let output = command.output()?;

    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(format!("Command failed: {}", stderr).into());
    }

    Ok(())
}

#[tokio::main]
async fn main() {
    init();

    let args = Args::parse();

    info!("Starting notifications server");
    info!("Hostname: {}", args.hostname);
    info!("Port: {}", args.port);
    info!("Notify command: {}", args.notify_cmd);

    let gotify_token = std::env::var("GOTIFY_TOKEN")
        .expect("GOTIFY_TOKEN environment variable must be set");

    let state = Arc::new(AppState {
        notify_cmd: args.notify_cmd,
        gotify_token,
        gotify_host: args.gotify_host,
    });

    let app = Router::new()
        .route("/notify", post(notify_handler))
        .route("/gotify", post(gotify_handler))
        .layer(CorsLayer::permissive())
        .with_state(state);

    let addr = format!("{}:{}", args.hostname, args.port);
    let listener = TcpListener::bind(&addr).await.unwrap();
    
    info!("Server running on http://{}", addr);
    info!("Send notifications to: POST http://{}/notify", addr);
    info!("Send gotify notifications to: POST http://{}/gotify", addr);
    
    axum::serve(listener, app).await.unwrap();
}
