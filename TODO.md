# TODO - Rust HTTP Notifications Server

## High Priority
- [ ] Set up basic Rust project structure with Cargo.toml
- [ ] Choose HTTP server framework (likely axum, actix-web, or warp)
- [ ] Implement command line argument parsing for hostname, port, and notify-cmd

## Medium Priority
- [ ] Create REST endpoint structure for receiving notifications
- [ ] Implement notification processing logic
- [ ] Add system command execution for notify-cmd parameter
- [ ] Implement proper error handling and logging
- [ ] Test the server with curl from docker container scenario

## Low Priority
- [ ] Add JSON request/response handling for the REST API
- [ ] Create basic documentation and usage examples

## Project Overview
Build a simple HTTP server in Rust that:
- Runs locally
- Exposes REST endpoint for Docker containers to send notifications
- Accepts hostname, port, and notify-cmd as command line arguments
- Executes configured notify command to display notifications on host

Example: Docker container completes task → calls HTTP endpoint with curl → server receives notification → executes notify-cmd to display on host
