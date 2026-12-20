# FlowNexus AI Web

PWA shell for GitHub Pages. This is the presentation layer, not an AI inference backend.

## Current status

The web shell is an initial scaffold. The Android native bridge and local inference streaming adapter are not implemented yet. The composer remains disabled intentionally; the page must not simulate responses or send private messages to the shared knowledge service.

## Publish

The workflow `.github/workflows/deploy-pages.yml` publishes the contents of this directory to GitHub Pages when changes reach `beta/neural-foundation`. In repository Settings → Pages, select **GitHub Actions** as the build and deployment source if Pages has not been enabled.

The expected project URL is `https://darvispolanco.github.io/FlowNexus-IA/`.

## Updating

Bump `CACHE_VERSION` in `sw.js` whenever changing the shell's asset set. The service worker precaches the versioned shell, removes older FlowNexus caches after activation, and uses network-first requests with cache fallback.

## Next

Implement and test the versioned Android bridge for local llama.cpp streaming, persistence and cancellation before enabling chat.
