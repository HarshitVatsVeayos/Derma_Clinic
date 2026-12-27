# VEAYOS Derma ClinicalOS — Project Rules

## Project Overview
- **Project:** VEAYOS Derma ClinicalOS (Dermatology clinic app).
- **Client:** Flutter (Android, iOS, Windows, macOS; Linux later).
- **Backend:** AWS Amplify Gen 2 (TypeScript), region `ap-south-1`.

## Design & Requirements
- `design/reference.html` is the source of truth for screens, fields, colours, and flow.
- `design/*.pdf` lists company requirements.
- Do not invent features.

## Code Comments (Mandatory)
A reviewer must understand the code without asking:
- Every file starts with a header: purpose, what uses it, and any security note.
- Every class and public function has a doc comment (`///` in Dart, `/** */` in TypeScript) covering purpose, inputs, output, and errors.
- Inside functions, comment each logical block and explain **WHY**, especially validation and permission checks.
- Keep comments true when code changes. Use simple English.

## Architecture & Structure
- Directory structure: `lib/core` and `lib/features/<name>/{data,domain,presentation}`.
- Screens never call AWS directly; they go through a repository.
- State management: Riverpod.
- Routing: `go_router`.
- Keep files concise: no file over about 300 lines.

## Security
- No secrets, keys, or passwords in code or Git.
- Never log names, phone numbers, diagnoses, tokens, or photo links.
- Never hash or store passwords ourselves; Cognito handles authentication.
- Every permission is enforced on the server.
- Use fake test data only.

## Working Style
- Show a plan before large changes.
- Check current official documentation for package versions.
- After each task, run `dart format`, `flutter analyze`, and `flutter test`, fix all errors, and report honestly what is not done or not verified.
