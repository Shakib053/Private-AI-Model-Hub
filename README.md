# Private AI Model Hub

An on-device AI workspace for iPhone and iPad, built with SwiftUI, Apple Foundation Models, and MLX Swift.

## Overview

Private AI Model Hub brings chat, text and document tasks, and saved results into one iOS app. On physical devices, it uses Apple Foundation Models when available or a downloaded MLX model. Conversations and saved results are stored on the device.

## iPhone Screenshots

See the workspace, on-device chat, and model catalog, then explore the built-in tools and saved results.

| AI workspace | On-device chat | Model catalog |
| :---: | :---: | :---: |
| <img src="docs/readme/01-AI-Workspace.jpg" width="225" alt="Home workspace with a ready model and task shortcuts"> | <img src="docs/readme/02-On-Device-Chat.jpg" width="225" alt="Dark mode chat with a follow-up question and a streamed response"> | <img src="docs/readme/03-Model-Catalog.jpg" width="225" alt="Searchable catalog with model details and download controls"> |

| Read image text | Summarize | Rewrite |
| :---: | :---: | :---: |
| <img src="docs/readme/04-Read-Image-Text.jpg" width="225" alt="Text recognized from a photographed page"> | <img src="docs/readme/05-Summarize.jpg" width="225" alt="Generated summary with Save, Copy, and Share controls"> | <img src="docs/readme/06-Rewrite.jpg" width="225" alt="Rewritten text displayed in dark mode"> |

| Extract | History | Settings |
| :---: | :---: | :---: |
| <img src="docs/readme/07-Extract.jpg" width="225" alt="Meeting dates, amounts, and key points grouped in an extraction result"> | <img src="docs/readme/08-History.jpg" width="225" alt="Searchable History with saved results and a pinned chat"> | <img src="docs/readme/09-Settings.jpg" width="225" alt="Settings with appearance controls and default model selection"> |

### App Preview

[View the 28-second MP4 demo](docs/readme/App-Preview.mp4) to see on-device chat, model browsing, image text recognition, and saved results in action.

## Features

- **Chat:** Stream and stop responses, continue saved conversations, regenerate or listen to a response, share a conversation, and switch between available models. Replies show formatted text, lists, tables, and code.
- **Assistants:** Pick a writing, study, coding, or ideas assistant for a chat, or write your own instructions.
- **Task workspace:** Summarize or rewrite text, extract dates and action items, read text from photos, and analyze PDF, TXT, or Markdown files. Summaries and document questions work on text of up to 60,000 characters. Save useful results for later.
- **Create Image:** Make pictures from a description with Apple's Image Playground (iOS 18.1 or later with Apple Intelligence). On iOS 27 or later, Apple makes the pictures on its Private Cloud Compute servers, not on the device.
- **Shortcuts:** Summarize or rewrite text from Siri, Spotlight, or the Shortcuts app (iOS 26 or later with Apple Intelligence).
- **History:** Search saved conversations and task results; rename, pin, or delete conversations.
- **Model catalog:** Choose from Qwen 3 0.6B, Gemma 3 1B, and Llama 3.2 1B 4-bit MLX models on physical devices. Track downloads and retry failed loads.
- **On-device options:** Use Apple Foundation Models when available, or select a downloaded MLX model as the default for new chats.
- **Personalization:** Choose system, light, or dark appearance and toggle haptic feedback.

## Project Structure

```text
Private AI Model Hub/
└── Private AI Model Hub/
    ├── App
    │   ├── PrivateAIModelHubApp.swift
    │   ├── ContentView.swift
    │   ├── MainTabView.swift
    │   ├── AppState.swift
    │   └── AppTab.swift
    ├── Core
    │   └── Models
    ├── Features
    │   ├── Chats
    │   ├── Home
    │   ├── Models
    │   ├── Onboarding
    │   └── Settings
    └── Shared
        └── UI
```

## Tech Stack

- Swift
- SwiftUI
- Observation framework
- SwiftData for conversations and saved results
- Apple Foundation Models
- MLX Swift LM for local model downloads and inference
- Tokenizers
- Vision and PDFKit for image text recognition and PDF reading

## Architecture

- `PrivateAIModelHubApp` defines the app entry point and launches the main SwiftUI scene.
- `ContentView` owns application state, appearance, and onboarding presentation.
- `MainTabView` owns type-safe navigation between Home, Models, History, and Settings.
- Each folder under `Features` owns its screens, state, and feature-specific components.
- `ChatViewModel` selects the chat backend and coordinates model initialization, prompts, streaming responses, and chat state.
- `Core/Models` contains application-wide domain models, while `Shared/UI` contains presentation primitives used by multiple features.

## Getting Started

### Requirements

- Xcode with the iOS 26 SDK.
- An iPhone or iPad running iOS 18 or later for on-device MLX inference, or a simulator for UI exploration. Apple Foundation Models requires iOS 26 or later and a supported device.
- Network access and enough free storage to download a model when using MLX on a physical device.

### Run the app

1. Open `Private AI Model Hub.xcodeproj` in Xcode.
2. Allow Swift Package Manager to resolve dependencies.
3. Select the `Private AI Model Hub` scheme and an iPhone, iPad, or simulator destination.
4. For a physical device, configure your development team in Xcode if signing is required, then build and run.
5. In the app, use Apple Foundation Models when available or download an MLX model from the Models tab. Downloaded models are reused on later launches.

The simulator does not run the app's physical-device MLX inference path. Chat works there only when Apple Foundation Models are available; otherwise, use a physical device to try chat. The app does not use a hosted chat provider.

### Data and model downloads

Conversations, saved task results, and created images are kept in the app's local storage. Create Image is the one AI feature that can send content off the device: on iOS 27 or later, the description and any picture you add go to Apple's servers. MLX model downloads require a network connection and use device storage. Review the model details in the app for the license that applies to each model.

## Localization

The app uses Apple's native String Catalogs. `Private AI Model Hub/Localizable.xcstrings` contains app text, and `Private AI Model Hub/InfoPlist.xcstrings` contains the camera and photo library permission descriptions. English is the source language. Additional languages can be added in Xcode's catalog editor; no localization package or custom language manager is required.

To add a language, open each catalog in Xcode, click **+** in the language sidebar, select the language, and enter its translations. Build in Xcode to update extracted strings. For command-line extraction, use `xcodebuild -exportLocalizations -project "Private AI Model Hub.xcodeproj" -localizationPath /tmp/Private-AI-Model-Hub-localizations -exportLanguage en CODE_SIGNING_ALLOWED=NO`. Test using **Product > Scheme > Edit Scheme > Run > Options > App Language**, including the double-length and right-to-left pseudolanguages for layout checks. The app uses the user's system or per-app language preference when translations are available.

Keep literal SwiftUI labels such as `Text("Settings")` as they are. Use `LocalizedStringKey` for reusable view parameters containing interface labels, and `String(localized: "…")` when app code needs a translated `String`, including status messages and errors. Preserve interpolation so translations can reorder values, and use catalog plural variants for counts. Picker tags, persistence identifiers, model names, and AI prompt instructions remain stable; user content and generated responses are not translated by the catalog. Existing saved conversation titles and task content retain their stored text.
