# OneNote to Obsidian

A **SwiftUI macOS app** (and CLI) that imports all your OneNote notebooks into an [Obsidian](https://obsidian.md) vault — preserving hierarchy, images, attachments, and internal links.

## Features

| Feature | Details |
|---------|---------|
| **GUI + CLI** | SwiftUI desktop app and `onenote-to-obsidian` command-line tool |
| **Full hierarchy** | Notebooks → Section Groups → Sections → Pages |
| **HTML → Markdown** | Headings, bold/italic/strikethrough, lists, tables, code blocks, checkboxes |
| **Images & attachments** | Downloaded locally to `_attachments/`, paths rewritten |
| **Internal links** | OneNote page links → Obsidian `[[wikilinks]]` |
| **YAML frontmatter** | `title`, `created`, `modified`, `notebook`, `section`, `onenote_id`, `onenote_url` |
| **Resume support** | Skips already-imported pages (matched by `onenote_id`) |
| **Concurrency** | Configurable parallel page downloads |
| **Secure auth** | OAuth2 PKCE — no secrets stored, tokens in macOS Keychain |

---

## Azure AD App Registration (required)

You must register a free Azure AD application to get a **Client ID**. This allows the app to authenticate with Microsoft on your behalf — no fees, no admin approval needed for personal accounts.

1. Go to **[portal.azure.com](https://portal.azure.com)** → **Azure Active Directory** → **App registrations** → **New registration**
2. Name: `OneNote to Obsidian` (or anything you like)
3. Supported account types: **Personal Microsoft accounts only** (or "any" for work accounts too)
4. Redirect URI:
   - For **GUI**: set type to `Public client / native` and URI to `msauth.com.onenote-to-obsidian://auth`
   - For **CLI**: set type to `Public client / native` and URI to `http://localhost:8765/auth`
5. Click **Register** → copy the **Application (client) ID**
6. Under **API permissions** → **Add a permission** → **Microsoft Graph** → **Delegated** → add:
   - `Notes.Read`
   - `User.Read`
   - `offline_access`
7. Click **Grant admin consent** (or have users consent individually on first sign-in)

---

## Installation

### Prerequisites
- macOS 13 (Ventura) or later
- Xcode 15+ (for the GUI) or Swift 5.9+ toolchain (for CLI only)

### CLI (Swift Package Manager)

```bash
# Clone
git clone https://github.com/stocastico/experiments.git
cd experiments/OneNoteToObsidian

# Build CLI
swift build -c release --target onenote-to-obsidian
cp .build/release/onenote-to-obsidian /usr/local/bin/

# Or run directly
swift run onenote-to-obsidian --help
```

### GUI (Xcode)

Open `OneNoteToObsidian/` in Xcode and run the `OneNoteGUI` scheme.

---

## CLI Usage

```bash
# Authenticate (opens browser)
export ONENOTE_CLIENT_ID="your-client-id-here"
onenote-to-obsidian auth

# List available notebooks
onenote-to-obsidian list-notebooks

# Import all notebooks
onenote-to-obsidian import --vault ~/Documents/MyVault

# Import specific notebooks
onenote-to-obsidian import \
  --vault ~/Documents/MyVault \
  --notebooks "Work Notes,Personal"

# Import with options
onenote-to-obsidian import \
  --vault ~/Documents/MyVault \
  --subfolder "OneNote Import" \
  --no-download-images \
  --concurrency 8

# Sign out
onenote-to-obsidian sign-out
```

### CLI flags

| Flag | Default | Description |
|------|---------|-------------|
| `--vault <path>` | *(required)* | Path to Obsidian vault root |
| `--notebooks <names>` | all | Comma-separated notebook names |
| `--subfolder <name>` | *(none)* | Subfolder inside vault |
| `--client-id <id>` | `$ONENOTE_CLIENT_ID` | Azure AD client ID |
| `--download-images / --no-download-images` | `true` | Download images locally |
| `--resolve-links / --no-resolve-links` | `true` | Rewrite internal links |
| `--frontmatter / --no-frontmatter` | `true` | Add YAML frontmatter |
| `--skip-existing` | `true` | Skip already-imported pages |
| `--concurrency <n>` | `4` | Parallel downloads |

---

## GUI Usage

1. Launch the app
2. Enter your **Azure AD Client ID** and click **Sign in with Microsoft**
3. Complete Microsoft login in the browser pop-up
4. Select which notebooks to import (or leave all checked)
5. Click **Choose…** to pick your Obsidian vault folder
6. Adjust import settings as needed
7. Click **Start Import**
8. Watch live progress, then open results in Finder

---

## Vault Structure

```
MyVault/
├── _attachments/          ← downloaded images & files
│   ├── diagram-1.png
│   └── report.pdf
│
├── Work Notebook/
│   ├── Meeting Notes/     ← section becomes a folder
│   │   ├── 2024-01-15.md
│   │   └── 2024-02-20.md
│   └── Projects/
│       └── Alpha/         ← section group → section
│           └── Spec.md
│
└── Personal/
    └── Journal/
        └── Day 1.md
```

### Note frontmatter

```yaml
---
title: "Meeting Notes - Q1 Review"
created: "2024-01-15T09:00:00Z"
modified: "2024-01-15T10:30:00Z"
notebook: "Work Notebook"
section: "Meeting Notes"
tags: []
onenote_id: "1-abc123def456..."
onenote_url: "https://graph.microsoft.com/v1.0/me/onenote/pages/..."
---
```

---

## Architecture

```
Sources/
├── OneNoteCore/              ← Shared library
│   ├── Authentication/       OAuth2 PKCE + Keychain token storage
│   ├── API/                  Microsoft Graph API client (paged, concurrent)
│   ├── Converter/            HTML parser + HTML→Markdown converter
│   │                         Image handler + Link resolver
│   ├── Obsidian/             Vault writer + Frontmatter builder
│   ├── Import/               Orchestrator (streaming progress events)
│   └── Models/               Data models + ImportConfig + ImportProgress
│
├── OneNoteGUI/               SwiftUI macOS app
│   └── Views/                Login, Setup, Notebook picker, Progress, Results
│
└── OneNoteCLI/               CLI (swift-argument-parser)
    └── CLI.swift             auth, list-notebooks, import, sign-out

Tests/
└── OneNoteCoreTests/
    ├── HTMLParserTests.swift
    ├── HTMLConverterTests.swift
    ├── LinkResolverTests.swift
    ├── FrontmatterBuilderTests.swift
    └── PathSanitizationTests.swift
```

---

## Running Tests

```bash
swift test
```

---

## Limitations & Known Issues

- **OneNote for Business / SharePoint notebooks**: supported, but requires additional Graph API permissions (`Sites.Read.All`). Add them in the Azure AD portal.
- **Very large pages**: pages with dozens of embedded videos or complex ink are simplified to text + attachment links.
- **Encrypted sections**: the Graph API does not expose encrypted section content.
- **File size**: the Microsoft Graph API caps resource downloads at ~50 MB per file.

---

## License

MIT
