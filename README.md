# PaperclipAI Menu Bar

A native macOS menu-bar utility for a local Paperclip checkout. It shows the
configured localhost URL, opens the board, and starts, stops, or restarts the
repo's managed development instance.

## Run

```sh
cd apps/paperclip-menubar
swift run
```

To use **Launch at login**, build an app bundle with `./build-app.sh`, move
`Paperclip Menu Bar.app` to Applications, open it, and enable the setting.
This launches the utility at login; use Start in the menu to start Paperclip.

On first launch, open **Settings** and point **Paperclip repository** at this
checkout if it was not detected automatically.

The utility uses the repository's existing lifecycle commands:

- Start: `pnpm dev:once`
- Stop: `pnpm dev:stop`
- Restart: stop, then start

It does not kill arbitrary listeners on port 3100. That keeps it constrained
to Paperclip dev services registered for the selected repository.

## RAG status

- Green — `GET /api/health` returned `200` with status `ok`.
- Amber — a Paperclip dev service is registered, but health has not passed
  yet (for example during startup or after a failure).
- Red — no healthy instance or registered Paperclip dev service was found.

The default address is `http://localhost:3100`, configurable from Settings.

Use **Check now** under GitHub updates to compare the running server's reported
commit with the default branch of `paperclipai/paperclip` on GitHub. The check
reports if the running commit is behind, ahead, or diverged; it does not update
your checkout. It needs a healthy server that reports a commit and GitHub API
access. Uncommitted local changes are not reflected in the comparison.
