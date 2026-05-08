<<<<<<< HEAD
# Two Person Circle

This repository contains a basic Flutter clone of a Life360-style app, limited to two users and tuned for Android and Windows builds.

## App

The Flutter app lives in [life360_clone](life360_clone).

## Run locally

```bash
cd life360_clone
flutter pub get
flutter run
```

## Build releases

```bash
cd life360_clone
flutter build apk --release
flutter build windows --release
```

## Optional relay backend

If you want the two-user circle to sync over a public URL, run the relay server in [backend/relay_server.py](backend/relay_server.py) and expose it with ngrok:

```bash
python backend/relay_server.py
ngrok http 8080
```

Put the private relay token and pairing code in [backend/credentials.json](backend/credentials.json).

## Release automation

A GitHub Actions workflow in [.github/workflows/release.yml](.github/workflows/release.yml) builds Android APK and Windows release artifacts on tag pushes.
=======
# life360-win

Installable Python package for the `life360.py` client in this repository.

## Install

```bash
pip install .
```

Install directly from GitHub:

```bash
pip install git+https://github.com/JnJarvis/life360-win.git
```

Install from a specific branch, tag, or commit:

```bash
pip install git+https://github.com/JnJarvis/life360-win.git@main
pip install git+https://github.com/JnJarvis/life360-win.git@v0.1.0
pip install git+https://github.com/JnJarvis/life360-win.git@<commit_sha>
```

Named requirement style:

```bash
pip install "life360-win @ git+https://github.com/JnJarvis/life360-win.git@main"
```

For editable/development install:

```bash
pip install -e .
```

## CLI Usage

After install, run:

```bash
life360-win
```

It will prompt for your Life360 email/phone and password, then fetch circle details.

## Python Usage

```python
from life360 import Life360Client

client = Life360Client()
if client.login("email_or_phone", "password"):
    circles = client.get_circles()
    print(circles)
```
>>>>>>> c8e766500147092cd191325ab2fc7bafa100c0da
