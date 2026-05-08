# Relay Server

This optional relay server stores the latest two-user circle state and can be exposed through ngrok.

## Run

```bash
python relay_server.py
```

## Credentials

Edit [credentials.json](credentials.json) with the relay token and pairing code you want the app to use.

## Public access

If the app needs to reach the relay from outside your local network, expose port 8080 with ngrok:

```bash
ngrok http 8080
```
