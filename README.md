Cursor ↔ Ollama Bridge
=======================

Expose your local Ollama to Cursor via a simple ngrok tunnel.

Quick Start
-----------
1) Make the launcher executable (one-time):

   ```bash
   chmod +x scripts/start-tunnel.sh app/CursorOllamaLauncher.command
   ```

2) Start the bridge:
   - Double‑click `app/CursorOllamaLauncher.command`, or
   - Run `./scripts/start-tunnel.sh`

   The script prints a URL like `https://<random>.ngrok-free.app/v1` and lists your local Ollama models.

3) Configure Cursor:
   - Settings → Models → API Keys → Override OpenAI Base URL: paste the printed URL
   - Settings → Models → API Keys → OpenAI API Key: any dummy value (e.g. `123`)
   - Settings → Models → Models: add any of the listed local models

Notes
-----
- Security: there is no authentication. While the tunnel is running, your local Ollama API is exposed on the internet via ngrok. Anyone with the URL can access it. Use at your own risk and stop the script to close access.
- Free ngrok URLs change each run; repeat the copy step when you restart.
- Optional env: `NGROK_AUTHTOKEN`, `OLLAMA_PORT`, `NGROK_REGION` are supported by the script.
