# App-bundled Audio Assets

Place demo audio files here so they are bundled into the iOS app via XcodeGen (see `Swift/project.yml`).

Suggested structure:

```
Swift/TACCELiOS/Resources/Audio/
  demo1.wav
  demo2.m4a
  demo3.mp3
```

Anything in this folder shows up under "Bundled Sample Audio" inside the iOS app, so you can ship ready-to-analyze examples without extra setup.

Supported by the offline analyzer/player code paths.
