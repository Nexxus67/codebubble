# codebubble

Select code in your IDE and a comic-book speech bubble pops up next to your cursor explaining what it does. A button in the bubble continues the conversation in a new terminal.

It runs on your existing Claude subscription by shelling out to the [`claude` CLI](https://code.claude.com) with the smallest model (Haiku). It needs no API key, and it never reads or stores your credentials.

```
 select code ──► ┌──────────────────────────────┐
                 │ Sorts the unique items of    │
                 │ `xs` by their length.        │
                 │ [Do you want to ask more?]   │
                 └─╲────────────────────────────┘
```

## How it works

1. A timer polls the focused IDE for its selected text (macOS Accessibility API).
2. If the selection is at least 15 characters and stays unchanged for 0.7s, it calls `claude -p --model haiku`. Tools, MCP servers, skills and settings are all disabled to keep the token cost minimal (about 900 tokens, under $0.001 per call).
3. The answer appears in a non-activating bubble, so your IDE keeps focus and your selection.
4. **Do you want to ask more?** opens Terminal running `claude --resume <session>`, so the chat continues with the snippet and explanation already in context.

Answers are cached per snippet, so re-selecting the same code costs nothing.

## Requirements

- macOS (uses Accessibility and AppKit)
- Xcode command line tools (`swiftc`)
- [Claude Code CLI](https://code.claude.com) installed and logged in (`claude` on your PATH)

## Build and run

```sh
swiftc -O codebubble.swift -o codebubble
./codebubble
```

On first run, grant Accessibility access to the terminal you launched it from (System Settings → Privacy & Security → Accessibility), then run it again.

Preview the bubble without selecting anything:

```sh
./codebubble --demo 'def f(xs): return sorted(set(xs), key=len)'
```

## Watched apps

VS Code, Cursor, Zed, Xcode and JetBrains IDEs (PyCharm, IntelliJ and so on). Edit the `ides` list at the top of `codebubble.swift` to add more.

## Limitations

- **Selected text is all the model sees.** It also gets the window title, which usually includes the file name, but never the rest of your project. The system prompt tells it to say what it can't tell instead of guessing, but a small model can still be wrong. Treat the bubble as a quick hint, not a code review.
- **Editor support depends on Accessibility.** VS Code and Cursor expose selections once `AXManualAccessibility` is set, which the app does. JetBrains IDEs expose little through Accessibility, so they may not work. Check your own setup, because this hasn't been verified in every IDE.
- **The bubble appears at the mouse cursor,** not at the selection's bounds. It looks right for mouse selections but is off for keyboard selections.
- **Each new selection that passes the filters is one model call.** The minimum length, the 0.7s settle time and the cache limit that, but they don't remove it.
- **Subscription use:** this drives your own logged-in CLI, but check Anthropic's current terms for your plan before relying on it.
- macOS only. A cross-platform version would need a different selection-detection layer.

## Files

- `codebubble.swift` is the whole app.
