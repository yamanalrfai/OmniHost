# OmniHost 🌐

**OmniHost** is a zero-configuration, local-first deployment engine that empowers non-technical users to install and manage self-hosted, open-source applications directly from a frictionless mobile app.

Built for the **JOSA Reclaim Hackathon**, OmniHost targets the **UX & Accessibility ("Grandma-Friendly")** and **Open Infrastructure Tooling** tracks.

## 🎯 The Vision

The open web is currently inaccessible to the average user. Deploying tools like Nextcloud, Matrix, or Ghost requires Linux command-line knowledge, Docker Compose configurations, and reverse-proxy routing. OmniHost bridges this gap. It provides an "App Store" experience on your phone that securely communicates with a local lightweight daemon to automate all container orchestration, routing, and provisioning.

**No terminals. No YAML files. Just tap "Install."**

## 🏗️ Architecture

OmniHost is strictly separated into two decoupled components to ensure maximum maintainability and extensibility:

1. **The Daemon (Backend Engine):** A hyper-lightweight Python service built with FastAPI and the Docker SDK. It runs on your home server, listening for WebSocket connections, and safely manages Docker containers using a fail-fast execution pattern.

2. **The Control Panel (Mobile App):** A cross-platform Flutter application providing a clean, accessible UI. It streams real-time installation progress directly from the daemon via WebSockets over the local network (no central cloud required).

## 📂 Repository Structure

```text
omnihost/
├── daemon/                 # Python Backend (Docker Orchestrator)
│   ├── main.py             # FastAPI WebSocket endpoints
│   ├── docker_manager.py   # Docker SDK abstractions
│   ├── models.py           # Pydantic data validation
│   └── recipes/            # JSON configs for supported open-source apps
└── mobile/                 # Flutter Mobile Client
    └── lib/                
        ├── main.dart       # App entry point & Theme
        ├── models/         # Data models (e.g., app_recipe.dart)
        ├── services/       # WebSocket API logic
        ├── screens/        # Main UI views (e.g., dashboard.dart)
        └── widgets/        # Reusable UI components
```

## 🚀 Getting Started

### Prerequisites

* **Server/Host Machine:** Docker Engine, Python 3.10+
* **Development Machine:** Flutter SDK

### 1. Run the Daemon

Clone the repository to the machine that will host your Docker containers (your "Home Server").

```bash
cd omnihost/daemon
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

### 2. Run the Mobile App

Open the `mobile` directory in your Flutter environment. Ensure you update the `daemonUrl` in the app to point to the IP address of your host machine.

```bash
cd omnihost/mobile
flutter run
```

## 🧩 Extensibility (Adding New Apps)

OmniHost is designed to be easily expanded by the open-source community. To add a new self-hosted app to the OmniHost catalog, simply add a new JSON configuration file to the `daemon/recipes/` directory mapping the Docker image and required ports. The mobile app will automatically detect and display it.

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
