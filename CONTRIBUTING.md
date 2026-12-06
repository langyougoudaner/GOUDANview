# Contributing to GOUDANview

Thank you for contributing to **GOUDANview**!

## License & Upstream Attribution

- GOUDANview is licensed under **GNU General Public License v3.0 (`GPL-3.0-only`)**.
- It builds on **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView)** (`v0.9.9-build.4`, `GPL-3.0-only`). Preserve all existing license and third-party notice files (`LICENSE`, `LICENSES/MIT.txt`, `Sources/QuotaView/Resources/ProviderIconNotices.txt`, `Sources/QuotaView/Resources/YamsNotices.txt`, `Resources/Fonts/AstaSans-OFL.txt`).

## Development Workflow

- Keep `main` clean and releasable; develop new features or fixes on `dev` or topic branches (`feat/...`, `fix/...`).
- Build locally without Xcode using:

```bash
./scripts/build-goudanview.sh
```

## Privacy & Safety Checklist Before Every Push

Never commit:
- API keys, tokens, private keys, or credentials
- Machine-local absolute paths (`/Users/...`)
- Personal tasks, prompts, calendar metadata, or `~/Library/Application Support/GOUDANview/` runtime JSON files
- Compiled app bundles, archives, or screenshots containing personal data (`dist/`, `.build/`, `*.app`, `*.zip`, `*.dmg`)

Run the pre-push privacy gate before pushing:

```bash
bash scripts/pre-push-privacy-check.sh
```
