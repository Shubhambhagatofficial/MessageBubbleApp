# BubbleMessageApp

A native iOS chat application built entirely with **SwiftUI**, **SwiftData**, and the **Observation** framework. It features bubble-style messaging, image attachments with multi-level caching, a simulated agent reply system, and seed data for immediate out-of-the-box demonstration.

---

## Table of Contents

- [Setup Instructions](#setup-instructions)
- [Project Structure](#project-structure)
- [Architecture Decisions](#architecture-decisions)
- [Features](#features)
- [Data Model](#data-model)
- [Image Pipeline](#image-pipeline)
- [Seed Data](#seed-data)
- [Assumptions](#assumptions)

---

## Setup Instructions

### Prerequisites

| Requirement       | Version                          |
|-------------------|----------------------------------|
| **Xcode**         | 16.0 or later (latest recommended) |
| **iOS Simulator** | iOS 17.0+                        |
| **macOS**         | Sonoma 14.0 or later             |
| **Swift**         | 5.0                              |

### Steps

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd BubbleMessageApp
   ```

2. **Open in Xcode**
   ```bash
   open BubbleMessageApp.xcodeproj
   ```

3. **Select a target device**
   - Choose any iOS 17+ simulator (e.g. iPhone 16) or a physical device from the scheme selector.

4. **Build and run**
   - Press `Cmd + R` or click the Run button.
   - On first launch, three sample conversations with pre-populated messages will appear automatically.

5. **Real device setup** (optional)
   - If testing camera or photo library on a physical device, ensure the following keys are present in the target's Info.plist:
     - `NSCameraUsageDescription`
     - `NSPhotoLibraryUsageDescription`

> **Note:** No third-party dependencies are used. There is no `Package.swift`, `Podfile`, or `Cartfile`. The project builds with Apple frameworks only.

---

## Project Structure

```
BubbleMessageApp/
├── BubbleMessageAppApp.swift              App entry point, SwiftDataStack setup
├── ContentView.swift                      Root view, injects repository via Environment
│
├── Domain/
│   ├── Entities/
│   │   ├── Chat.swift                     Pure value-type chat model
│   │   └── Message.swift                  Message model + MessageType, MessageFile
│   └── Repositories/
│       └── ChatRepositoryProtocol.swift   Abstract CRUD interface
│
├── Core/Presistence/
│   ├── ChatModel.swift                    @Model — SwiftData chat entity
│   ├── MessageModel.swift                 @Model — SwiftData message entity
│   ├── LocalChatRepository.swift          Concrete SwiftData repository
│   └── SwiftDataStack.swift               ModelContainer init + first-launch seeding
│
├── Features/
│   ├── Chat/
│   │   ├── ViewModels/
│   │   │   └── ChatDetailViewModel.swift  Thread state, grouping, agent replies
│   │   └── Views/
│   │       ├── ChatDetailView.swift       Message list (LazyVStack + ScrollView)
│   │       ├── ChatInputBar.swift         Text field + send + attachment button
│   │       ├── MessageBubbleView.swift    Text/file bubble renderer
│   │       ├── FileBubbleView.swift       Image bubble with async thumbnail
│   │       ├── FullscreenImageViewer.swift Pinch-to-zoom image viewer
│   │       ├── AttachmentSourceMenu.swift Camera/gallery chooser
│   │       └── CameraPickerView.swift     UIImagePickerController wrapper
│   └── Conversations/
│       ├── ViewModels/
│       │   └── ChatListViewModel.swift    Chat list state and sorting
│       └── Views/
│           ├── ChatListView.swift         Conversation list + new chat + delete
│           └── ChatRowView.swift          Single row (title, preview, timestamp)
│
└── Common/Utilities/
    ├── ImageCache.swift                   Actor-isolated in-memory image store
    ├── ImageFileManager.swift             Disk save, remote URL download
    ├── ThumbnailGenerator.swift           Multi-level thumbnail pipeline
    ├── RelativeTimestampFormatter.swift   "2h ago", "Yesterday", etc.
    └── KeyboardObserver.swift             Keyboard height tracker (reference utility)
```

---

## Architecture Decisions

### 1. Clean Layered Architecture

The codebase follows a layered separation of concerns:

```
┌──────────────────────────────────────┐
│  Features (Views + ViewModels)       │  SwiftUI presentation layer
├──────────────────────────────────────┤
│  Domain (Entities + Protocol)        │  Pure value types, no framework deps
├──────────────────────────────────────┤
│  Core/Persistence (SwiftData)        │  Concrete storage implementation
├──────────────────────────────────────┤
│  Common/Utilities                    │  Shared services (cache, images)
└──────────────────────────────────────┘
```

- **Domain entities** (`Chat`, `Message`) are plain `struct` types with no SwiftData or SwiftUI imports — they can be tested, serialised, and passed across layers without coupling.
- **`ChatRepositoryProtocol`** abstracts all data operations behind a protocol. Views and ViewModels depend only on the protocol, making it straightforward to swap in a mock for testing or replace SwiftData with a network layer.
- **`LocalChatRepository`** is the sole concrete implementation, mapping between SwiftData `@Model` classes and domain structs.

### 2. `@Observable` over `ObservableObject`

`ChatDetailViewModel` uses the iOS 17+ `@Observable` macro instead of `ObservableObject`. This enables **fine-grained property tracking**: SwiftUI only invalidates views that read the specific property that changed.

| Scenario | `ObservableObject` | `@Observable` |
|---|---|---|
| User types in input field | Entire message list re-renders | Only `ChatInputBar` re-renders |
| New message appended | Entire body re-evaluates | Only `groupedMessages` consumers update |

This eliminates frame drops during typing in threads with hundreds of messages.

### 3. `LazyVStack` + `ScrollView` instead of `List`

A `List` adds default row chrome (separators, selection highlighting, swipe infrastructure) that conflicts with chat bubble styling. `LazyVStack` inside a `ScrollView` provides:

- Lazy row instantiation (off-screen rows are deallocated)
- Full control over spacing, padding, and animations
- Compatibility with `ScrollViewReader` for scroll-to-message
- `.defaultScrollAnchor(.bottom)` for initial bottom-anchored layout

### 4. Optimistic Persistence

When the user sends a message, the ViewModel appends it to the in-memory array **immediately** (the UI updates with zero delay), then fires an unstructured `Task` for the SwiftData write. If the write fails, the optimistic row is rolled back and an error alert is shown. This keeps the send animation instant regardless of I/O latency.

### 5. File-Based Image Storage

Images are saved to `~/Library/Application Support/Bubble/images/` as JPEG files. The database stores only the file path string (~80 bytes). This avoids:

- Loading multi-megabyte blobs into memory on every message fetch
- Duplicating image data in both the SQLite page cache and the UIImage decode buffer

Thumbnails are cached separately in `~/Library/Caches/Bubble/thumbnails/` and are regeneratable from the source image.

### 6. Actor-Based Concurrency

- **`ImageCache`** — An `actor` provides compile-time thread-safety for the in-memory image dictionary without locks or dispatch queues.
- **`AgentReplyScheduler`** — An `actor` atomically manages reply state (lock acquisition, message counting, threshold rolling) to prevent duplicate agent replies during message bursts.

### 7. Remote Image Resolution

Seed data references remote Unsplash URLs. Rather than blocking app launch with downloads, the `ThumbnailGenerator` and `ImageFileManager` lazily resolve remote URLs on first display: download once, save locally, and serve from disk on subsequent loads. A deterministic hash-based filename prevents re-downloads.

---

## Features

### Chat List
- Conversations sorted by most recent activity
- Each row displays title, last message preview, and relative timestamp
- Floating compose button creates a new chat and navigates directly to it
- Swipe-to-delete with confirmation dialog
- Error state alerts

### Chat Thread
- Messages grouped by calendar day with section headers ("Today", "Yesterday", "Monday, Dec 20")
- User and agent bubbles with distinct colours and iMessage-style rounded corners
- Editable chat title via toolbar tap (inline alert with save/cancel)
- Auto-titling: the first message sent in a new chat becomes its title
- Typing indicator (three animated dots) while agent composes
- Auto-scroll to new messages and typing indicator

### Attachments
- Attachment menu with Camera and Photo Library options
- Camera capture via `UIImagePickerController`
- Photo Library via `PhotosUI` picker
- Image thumbnails displayed inline (216 x 160 pt) with loading/error states
- Tap to open fullscreen viewer

### Fullscreen Image Viewer
- Pinch-to-zoom (1x to 5x) with boundary clamping
- Drag-to-pan when zoomed
- Swipe-down to dismiss at 1x
- Double-tap to reset zoom
- Close button always visible

### Agent Reply System
- Actor-based scheduler triggers replies after 4-5 user messages (randomised)
- 800ms debounce prevents rapid-fire duplicate replies
- 1-2 second simulated typing delay
- 30% chance of image reply, 70% text reply
- Atomic lock prevents concurrent reply generation

---

## Data Model

### Domain Entities

```
Chat
├── id: UUID
├── title: String
├── lastMessage: String?
├── lastMessageTimestamp: Date?
├── createdAt: Date
└── updatedAt: Date

Message
├── id: UUID
├── chatId: UUID
├── message: String
├── type: MessageType (.text | .file)
├── file: MessageFile?
│   ├── path: String
│   ├── fileSize: Int
│   └── thumbnail: FileThumbnail?
│       └── path: String
├── sender: MessageSender (.user | .agent)
└── timestamp: Date
```

### SwiftData Models

`ChatModel` and `MessageModel` mirror the domain entities with a `@Relationship(deleteRule: .cascade)` from chat to messages. File metadata is flattened into scalar fields on `MessageModel` to avoid nested `@Model` complexity.

---

## Image Pipeline

The thumbnail system uses a **five-level lookup** (fastest to slowest):

```
1. Memory cache (ImageCache actor)          ~0.1 µs
2. Disk cache (Caches/Bubble/thumbnails/)   ~1 ms
3. Pre-existing thumbnail path from DB      ~1 ms
4. Remote URL download + local save         ~200-2000 ms (first time only)
5. Generate from source image               ~5-50 ms
```

- `UIImage.preparingThumbnail(of:)` uses ImageIO's efficient pipeline — it reads only the image header where possible, avoiding full-resolution decode.
- `.task(id: file.path)` on `FileBubbleView` ensures SwiftUI cancels the load when a cell scrolls off-screen.
- Remote URLs are downloaded once and saved locally with a deterministic hash filename — subsequent displays are served from disk.

---

## Seed Data

On first launch, `SwiftDataStack.seedIfNeeded()` inserts three sample conversations (guarded by a `UserDefaults` flag to run only once):

| Chat | Messages | Includes Images |
|------|----------|-----------------|
| Mumbai Flight Booking | 10 | 2 (Unsplash URLs) |
| Hotel Reservation Help | 8 | No |
| Restaurant Recommendations | 7 | No |

Image URLs point to Unsplash and are downloaded lazily on first display, then served from the local filesystem on all subsequent loads.

---

## Assumptions

1. **iOS 17+ required** — The app uses `@Observable`, `SwiftData`, `.defaultScrollAnchor(.bottom)`, and `onChange` with the two-parameter closure form, all of which require iOS 17.0 or later.

2. **Network access for seed images** — The two image messages in the "Mumbai Flight Booking" chat reference remote Unsplash URLs. An active internet connection is needed on first display to download and cache them locally. After the initial download, images are served entirely from disk.

3. **Camera/Photo Library permissions** — The app includes camera and photo library picker code. When running on a physical device, the appropriate `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` keys must be added to the target's Info.plist. On the simulator, the photo library works without additional configuration; the camera is unavailable.

4. **Single-user, local-only** — All data is persisted locally via SwiftData. There is no remote API, authentication, or multi-device sync. The repository protocol is designed to make adding a network layer straightforward.

5. **Agent replies are simulated** — The agent does not use any AI or network service. Replies are selected randomly from a static pool after a configurable debounce delay, purely for demonstration purposes.

6. **No third-party dependencies** — The project uses only Apple-provided frameworks (SwiftUI, SwiftData, PhotosUI, UIKit, Foundation, Observation). This eliminates dependency management overhead and ensures compatibility with any standard Xcode installation.
