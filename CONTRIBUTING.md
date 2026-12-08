# Contributing to PDF Analyst

Thanks for helping out. Bug reports, feature ideas and pull requests are all welcome.

## Reporting a bug

Open an issue with the **Bug report** template. Include your macOS version, the app version (**PDF Analyst ▸ About**), the steps to reproduce, and what you expected to happen. Please attach a sample PDF if you can, but never one that holds personal information.

## Suggesting a feature

Open an issue with the **Feature request** template and describe the problem you want solved, not only the solution.

## Working on the code

1. Fork the repo and create a branch from `main`.
2. Build and run the checks:
   ```bash
   ./scripts/package.sh && ./scripts/check.sh
   ```
   (`./build.sh` does the same and also installs the app to `/Applications`.)
3. Keep changes focused. One fix or feature per pull request.
4. If you change how annotations, forms, signatures or the Tools page behave, add a check to `Tests/roundtrip.swift` or `Tests/ops_check.swift`.
5. Open a pull request and fill in the template. CI must pass.

## Code style

- Swift 6 with AppKit and PDFKit, targeting macOS 13 or later. No third-party dependencies.
- Document operations go in `PDFOps*.swift` with no UI code, so the checks can exercise them directly.
- Use plain language in the UI. Say what will happen, and keep the user's original file safe unless they choose to overwrite it.
- Match the surrounding code: two-space indentation, and short comments that explain why.

## Clean-room rule

PDF Analyst is an original implementation. Do not contribute code, artwork, icons or text copied from other PDF apps, including closed-source ones.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
