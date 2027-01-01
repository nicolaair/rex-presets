# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.0] - 2027-01-01

### Added

- `tab_refresh` redraws Rex for Mac when it keeps showing the previous tab's content: with `alt+cmd+r` and, with the tracker running, after each tab switch.

## [0.3.0] - 2026-12-03

### Added

- `require("rex_presets").setup` enables presets by name and group.
- The `rex-presets` command lists presets and groups and adds or removes them in the Rex config, honoring `REX_CONFIG`.

## [0.2.0] - 2026-12-03

### Added

- `clear_screen` clears the focused pane's screen and scrollback with `cmd+l`.
- `typography` types an em dash with `alt+shift+-` and supports custom character bindings.

## [0.1.0] - 2026-12-02

### Added

- `tab_after_current` opens a shell tab after the current one, in the current pane's directory.
- `attention_next` jumps to the next pane that needs attention, unseen panes first with the optional tracker.
- `agent_worktree` opens a Git worktree in a new tab and runs the selected agent in its shell.
